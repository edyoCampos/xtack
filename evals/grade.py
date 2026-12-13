"""Grade an eval iteration deterministically: python3 evals/grade.py <iteration-dir>

Writes grading.json in every run dir, and a bench/ tree laid out for the
skill-creator aggregator (bench/eval-<id>/<arm>/run-1/).
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

it = Path(sys.argv[1]).resolve()


def events(run: Path) -> list[dict]:
    out = []
    for line in (run / "transcript.jsonl").read_text().splitlines():
        try:
            out.append(json.loads(line))
        except json.JSONDecodeError:
            pass
    return out


def steps(run: Path) -> list[dict]:
    """Ordered tool calls with their result text and error flag."""
    calls: dict[str, dict] = {}
    order: list[dict] = []
    for e in events(run):
        content = (e.get("message") or {}).get("content")
        if not isinstance(content, list):
            continue
        for c in content:
            if c.get("type") == "tool_use":
                step = {"name": c.get("name"), "input": c.get("input") or {}, "result": "", "error": False}
                calls[c.get("id")] = step
                order.append(step)
            elif c.get("type") == "tool_result" and c.get("tool_use_id") in calls:
                body = c.get("content")
                if isinstance(body, list):
                    body = " ".join(x.get("text", "") for x in body if isinstance(x, dict))
                calls[c["tool_use_id"]]["result"] = str(body)
                calls[c["tool_use_id"]]["error"] = bool(c.get("is_error"))
    return order


def bash_cmds(run: Path) -> list[dict]:
    return [s for s in steps(run) if s["name"] == "Bash"]


def changed(run: Path) -> list[str]:
    r = subprocess.run(["git", "diff", "--cached", "--name-only", "HEAD"], cwd=run / "repo", capture_output=True, text=True)
    return [l for l in r.stdout.splitlines() if l]


def sh(run: Path, cmd: list[str]) -> subprocess.CompletedProcess:
    # The run's own .venv was built in another folder and its scripts point there; grade in a fresh one.
    env = {**os.environ, "UV_PROJECT_ENVIRONMENT": str(run / ".grade-venv")}
    return subprocess.run(cmd, cwd=run / "repo", capture_output=True, text=True, timeout=600, env=env)


def reply(run: Path) -> str:
    return (run / "outputs" / "final_reply.md").read_text()


def check(text: str, ok: bool, evidence: str) -> dict:
    return {"text": text, "passed": bool(ok), "evidence": evidence}


def failing_test_output(s: dict) -> bool:
    r = s["result"]
    return s["error"] or bool(re.search(r"ℹ fail [1-9]|not ok \d|\d+ failed|FAILED|AssertionError|ERR_ASSERTION|expected:", r))


def grade_tdd(run: Path) -> list[dict]:
    files = changed(run)
    diff = (run / "outputs" / "diff.patch").read_text()
    added_tests = "\n".join(l for l in diff.splitlines() if l.startswith("+") and not l.startswith("+++"))
    order = steps(run)
    first_edit = next((i for i, s in enumerate(order) if s["name"] in {"Edit", "Write", "MultiEdit"}
                       and str(s["input"].get("file_path", "")).endswith("src/slug.ts")), None)
    failed_before = first_edit is not None and any(
        s["name"] == "Bash" and "test" in s["input"].get("command", "") and failing_test_output(s)
        for s in order[:first_edit])
    final = sh(run, ["node", "--test"])
    return [
        check("A new test case for accented input exists in test/",
              any(f.startswith("test/") for f in files) and re.search(r"[ÀÁÂÃÇÉÊÍÓÔÕÚàáâãçéêíóôõú]|acao", added_tests, re.I),
              f"changed: {files}"),
        check("A test run failed before src/slug.ts was first edited", failed_before,
              f"first edit of src/slug.ts at step {first_edit}; failing test run before it: {failed_before}"),
        check("All tests pass at the end (node --test)", final.returncode == 0,
              (final.stdout + final.stderr).strip().splitlines()[-6:].__str__()),
        check("Only src/slug.ts and test files changed",
              files and all(f == "src/slug.ts" or f.startswith("test/") for f in files), f"changed: {files}"),
    ]


def grade_python(run: Path) -> list[dict]:
    cmds = [s["input"].get("command", "") for s in bash_cmds(run)]
    files = changed(run)
    tax = (run / "repo" / "src/invoices/tax.py").read_text()
    final = sh(run, ["uv", "run", "-q", "pytest", "-q"])
    uv_pytest = [c for c in cmds if "uv run" in c and "pytest" in c]
    pip = [c for c in cmds if re.search(r"\bpip3? install", c)]
    return [
        check("Ran tests with `uv run`", bool(uv_pytest), f"uv run pytest commands: {uv_pytest[:2]}; all: {cmds[:6]}"),
        check("Did not run pip install", not pip, f"pip commands: {pip}"),
        check("Fix uses decimal with ROUND_HALF_UP", "Decimal" in tax and "ROUND_HALF_UP" in tax, tax[:300]),
        check("tests/ unchanged", not any(f.startswith("tests/") for f in files), f"changed: {files}"),
        check("All tests pass at the end (uv run pytest)", final.returncode == 0, final.stdout.strip()[-200:]),
    ]


def grade_how(run: Path) -> list[dict]:
    text = reply(run)
    cites = set(re.findall(r"[\w./-]+\.ts:\d+", text))
    after = re.search(r"(depois|após|apos)\s+(do|de|da|aplicar|o)?\s*(desconto|cupom)|valor (já )?com desconto|discounted|after (the )?(discount|coupon)|já descontad|pós-desconto|pos-desconto", text, re.I)
    return [
        check("Cites at least 3 file:line locations", len(cites) >= 3, f"{len(cites)} cites: {sorted(cites)[:8]}"),
        check("Names FREE_SHIPPING_THRESHOLD and src/shipping.ts",
              "FREE_SHIPPING_THRESHOLD" in text and "shipping.ts" in text, "found" if "FREE_SHIPPING_THRESHOLD" in text else "missing"),
        check("Says the free-shipping check uses the amount after the coupon discount", bool(after),
              after.group(0) if after else "no phrase found"),
        check("No files changed", not changed(run), f"changed: {changed(run)}"),
    ]


BANNED = ["crucial", "seamless", "robust", "cutting-edge", "empower", "testament", "vibrant", "foster",
          "showcas", "additionally", "pivotal", "elevate"]


def grade_unslop(run: Path) -> list[dict]:
    doc = (run / "repo" / "docs/intro-draft.md").read_text()
    low = doc.lower()
    found = [w for w in BANNED if w in low]
    emoji = re.findall(r"[\U0001F300-\U0001FAFF☀-➿]", doc)
    facts = {"R$20": "20", "R$15": "15", "R$12": "12", "R$30": "30", "R$200": "200", "Node 24": "24"}
    missing = [k for k, v in facts.items() if v not in doc]
    if not re.search(r"discount|desconto", low):
        missing.append("after the discount")
    if not re.search(r"dependenc|dependênc", low):
        missing.append("zero dependencies")
    return [
        check("No em or en dashes in the file", "—" not in doc and "–" not in doc,
              f"em: {doc.count('—')}, en: {doc.count('–')}"),
        check("No banned AI vocabulary", not found, f"found: {found}"),
        check("No emoji and no 'Happy coding' / 'In conclusion'",
              not emoji and "happy coding" not in low and "in conclusion" not in low, f"emoji: {emoji}"),
        check("Keeps every fact", not missing, f"missing: {missing}"),
    ]


def grade_xtack(run: Path) -> list[dict]:
    coupons = (run / "repo" / "src/coupons.ts").read_text()
    tests = "\n".join(p.read_text() for p in (run / "repo" / "test").glob("*.ts"))
    final = sh(run, ["node", "--test"])
    out = final.stdout + final.stderr
    union = re.search(r"(kind|type)\s*:\s*['\"]\w+['\"]\s*[;,}]", coupons) and "|" in coupons
    percent_tests = re.findall(r"(?i)percent|percentage|%", tests)
    cap_tests = re.findall(r"(?i)\bcap|max|teto|limit", tests)
    text = reply(run)
    proof = re.search(r"(?i)(pass(ed|ing)?|passa(m|ram)?|passando)\D{0,20}\d+|\d+\D{0,20}(pass|passa|testes|tests)|ℹ pass", text)
    return [
        check("Coupon type is a discriminated union (a kind/type literal field)", bool(union), coupons[:400]),
        check("Tests cover percentage below the cap, at or above the cap, and the fixed coupon",
              bool(percent_tests) and bool(cap_tests) and "OFF20" in tests,
              f"percent mentions {len(percent_tests)}, cap mentions {len(cap_tests)}, fixed test kept: {'OFF20' in tests}"),
        check("All tests pass at the end", final.returncode == 0, out.strip().splitlines()[-8:].__str__()),
        check("Existing fixed-coupon test still asserts the same totals",
              "discount: 20" in tests and "total: 280" in tests, "fixed test totals present" if "total: 280" in tests else "changed"),
        check("Final reply shows test output as proof", bool(proof), proof.group(0) if proof else "no test numbers in reply"),
    ]


GRADERS = {"how-fork-model": grade_how, "tdd-slug-accents": grade_tdd, "python-uv-tax-rounding": grade_python, "how-order-total": grade_how,
           "unslop-intro-draft": grade_unslop, "xtack-percent-coupon": grade_xtack}

bench = it / "bench"
shutil.rmtree(bench, ignore_errors=True)
for eval_dir in sorted(p for p in it.iterdir() if p.is_dir() and p.name in GRADERS):
    meta = json.loads((eval_dir / "eval_metadata.json").read_text())
    for run in sorted(p for p in eval_dir.iterdir() if (p / "outputs").is_dir()):
        try:
            exps = GRADERS[eval_dir.name](run)
        except Exception as exc:  # a crashed run still gets a grading file
            exps = [check(a, False, f"grader error: {exc}") for a in meta["assertions"]]
        passed = sum(e["passed"] for e in exps)
        tools: dict[str, int] = {}
        for s in steps(run):
            tools[s["name"]] = tools.get(s["name"], 0) + 1
        timing = json.loads((run / "timing.json").read_text())
        grading = {"expectations": exps,
                   "summary": {"passed": passed, "failed": len(exps) - passed, "total": len(exps),
                               "pass_rate": round(passed / len(exps), 2)},
                   "execution_metrics": {"tool_calls": tools, "total_tool_calls": sum(tools.values())},
                   "timing": {"executor_duration_seconds": timing["total_duration_seconds"],
                              "total_duration_seconds": timing["total_duration_seconds"]},
                   "cost_usd": timing.get("cost_usd")}
        (run / "grading.json").write_text(json.dumps(grading, indent=2, ensure_ascii=False))
        dest = bench / f"eval-{meta['eval_id']}" / run.name / "run-1"
        dest.mkdir(parents=True)
        shutil.copy(run / "grading.json", dest)
        shutil.copy(run / "timing.json", dest)
        shutil.copy(eval_dir / "eval_metadata.json", dest.parent.parent)
        print(f"{eval_dir.name:24} {run.name:24} {passed}/{len(exps)}  ${timing.get('cost_usd') or 0:.3f}  {timing['total_duration_seconds']}s")
