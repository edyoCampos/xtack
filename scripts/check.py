#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["pyyaml>=6"]
# ///
"""Static checks for the xtack repo. Run: ./scripts/check.py (exit 1 on any error).

Field lists come from https://code.claude.com/docs/en/claude-directory (frontmatter by file).
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
SKILL_FIELDS = {
    "name", "description", "when_to_use", "argument-hint", "arguments",
    "disable-model-invocation", "user-invocable", "allowed-tools", "disallowed-tools",
    "model", "effort", "context", "agent", "background", "hooks", "paths", "shell",
    "metadata", "license", "compatibility",
}
AGENT_FIELDS = {
    "name", "description", "tools", "disallowedTools", "model", "permissionMode",
    "maxTurns", "autoCompactWindow", "skills", "mcpServers", "hooks", "memory",
    "background", "effort", "isolation", "color", "initialPrompt", "omitClaudeMd",
    "experimental",
}
RULE_FIELDS = {"paths"}
MODELS = {"opus", "sonnet", "haiku", "inherit"}
EFFORTS = {"low", "medium", "high", "xhigh", "max"}
BUILTIN_AGENTS = {"Explore", "Plan", "general-purpose"}
BANNED = re.compile(r"\b(cursor|poteto|pstack|gemini|grok|fable|bugbot)\b", re.I)
BANNED_OK = re.compile(r"endCursor|recursor|const cursor|cursor is exhausted|\"bugbot\"|includes\(\"bugbot\"\)", re.I)
DESC_LIMIT = 1536
LINE_LIMIT = 500

errors: list[str] = []


def err(path: Path, msg: str) -> None:
    errors.append(f"{path.relative_to(ROOT)}: {msg}")


def frontmatter(path: Path) -> tuple[dict, str]:
    text = path.read_text()
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if not m:
        return {}, text
    try:
        data = yaml.safe_load(m.group(1)) or {}
    except yaml.YAMLError as e:
        err(path, f"frontmatter does not parse: {e}")
        return {}, text
    return data, text[m.end():]


def check_links(path: Path, body: str, skill_dir: Path | None) -> None:
    for target in re.findall(r"\]\(([^)#\s]+)\)", body):
        if "://" in target or target.startswith("mailto:"):
            continue
        if not (path.parent / target).exists():
            err(path, f"broken link {target}")
    if skill_dir is not None:
        for rel in re.findall(r"\$\{CLAUDE_SKILL_DIR\}/([\w./<>-]+)", body):
            if "<" in rel:
                continue
            if not (skill_dir / rel).exists():
                err(path, f"missing ${{CLAUDE_SKILL_DIR}}/{rel}")


def check_skills() -> dict[str, dict]:
    skills: dict[str, dict] = {}
    for base in (ROOT / "skills", ROOT / "extras"):
        for md in sorted(base.glob("*/SKILL.md")):
            fm, body = frontmatter(md)
            skills[md.parent.name] = fm
            if not fm:
                err(md, "missing frontmatter")
                continue
            for key in sorted(set(fm) - SKILL_FIELDS):
                err(md, f"unknown skill field '{key}'")
            if fm.get("name") != md.parent.name:
                err(md, f"name '{fm.get('name')}' differs from folder '{md.parent.name}'")
            desc = str(fm.get("description", "")) + str(fm.get("when_to_use", ""))
            if not desc.strip():
                err(md, "empty description")
            if len(desc) > DESC_LIMIT:
                err(md, f"description is {len(desc)} chars, limit {DESC_LIMIT}")
            if "<" in desc or ">" in desc:
                err(md, "angle brackets in description render escaped")
            if fm.get("model") not in (None, *MODELS):
                err(md, f"model '{fm.get('model')}' is not one of {sorted(MODELS)}")
            if fm.get("effort") not in (None, *EFFORTS):
                err(md, f"effort '{fm.get('effort')}' is not valid")
            if fm.get("agent") and fm.get("context") != "fork":
                err(md, "agent is set without context: fork")
            lines = md.read_text().count("\n")
            if lines > LINE_LIMIT:
                err(md, f"{lines} lines, keep SKILL.md under {LINE_LIMIT}")
            check_links(md, body, md.parent)
    return skills


def check_agents(skills: dict[str, dict]) -> set[str]:
    names: set[str] = set()
    for md in sorted((ROOT / "agents").glob("*.md")):
        fm, body = frontmatter(md)
        for key in sorted(set(fm) - AGENT_FIELDS):
            err(md, f"unknown agent field '{key}'")
        name = fm.get("name")
        if not name or ":" in str(name) or not fm.get("description"):
            err(md, "agent needs a name without ':' and a description")
        names.add(str(name))
        if fm.get("model") not in (None, *MODELS):
            err(md, f"model '{fm.get('model')}' is not one of {sorted(MODELS)}")
        if fm.get("effort") not in (None, *EFFORTS):
            err(md, f"effort '{fm.get('effort')}' is not valid")
        for s in fm.get("skills") or []:
            if s not in skills:
                err(md, f"preloads unknown skill '{s}'")
            elif skills[s].get("disable-model-invocation"):
                err(md, f"preloads '{s}', which has disable-model-invocation and cannot be preloaded")
    return names


def check_skill_agents(skills: dict[str, dict], agents: set[str]) -> None:
    for name, fm in skills.items():
        agent = fm.get("agent")
        if agent and agent not in agents | BUILTIN_AGENTS:
            err(ROOT / "skills" / name / "SKILL.md", f"fork agent '{agent}' does not exist")


def check_rules() -> None:
    for md in sorted((ROOT / "rules").glob("**/*.md")):
        fm, body = frontmatter(md)
        for key in sorted(set(fm) - RULE_FIELDS):
            err(md, f"unknown rule field '{key}'")
        check_links(md, body, None)


def check_banned() -> None:
    for path in ROOT.rglob("*"):
        rel = path.relative_to(ROOT)
        if not path.is_file() or rel.parts[0] in {".git", ".workspace"} or "node_modules" in rel.parts:
            continue
        if rel.name in {"LICENSE", "check.py", "no-ai-attribution.py"} or path.suffix in {".png", ".jpg", ".lock"}:
            continue
        try:
            text = path.read_text()
        except UnicodeDecodeError:
            continue
        for n, line in enumerate(text.splitlines(), 1):
            if BANNED.search(line) and not BANNED_OK.search(line):
                err(path, f"line {n}: leftover upstream name: {line.strip()[:80]}")


def check_playbook_links() -> None:
    for md in sorted((ROOT / "skills").glob("*/playbooks/*.md")) + sorted((ROOT / "skills").glob("*/references/*.md")):
        check_links(md, md.read_text(), None)
        for rel in re.findall(r"`(\.\./scripts/[\w./-]+)", md.read_text()):
            if not (md.parent / rel).exists():
                err(md, f"missing {rel}")


skills = check_skills()
agents = check_agents(skills)
check_skill_agents(skills, agents)
check_rules()
check_playbook_links()
check_banned()
for e in errors:
    print(f"error: {e}")
print(f"{len(skills)} skills, {len(agents)} agents checked, {len(errors)} errors")
sys.exit(1 if errors else 0)
