#!/usr/bin/env bash
# Link xtack into ~/.claude. Safe to rerun: links that already point here are kept.
#   ./link.sh                    link every skill, the agents, and the rules
#   ./link.sh extras/<skill>...  also link the named extras
#   ./link.sh --remove           remove every link that points into this repo
set -eu
repo=$(cd "$(dirname "$0")" && pwd)
home=${CLAUDE_CONFIG_DIR:-$HOME/.claude}

if [ "${1:-}" = "--remove" ]; then
	for l in "$home"/skills/* "$home/agents/xtack" "$home/rules/xtack" "$home/hooks/xtack"; do
		[ -L "$l" ] || continue
		case "$(readlink "$l")" in "$repo"/*) rm "$l" && echo "removed: $l" ;; esac
	done
	exit 0
fi
mkdir -p "$home/skills" "$home/agents" "$home/rules"

link() { # link <target> <link path>
	if [ -L "$2" ] && [ "$(readlink -f "$2")" = "$(readlink -f "$1")" ]; then return; fi
	if [ -e "$2" ] || [ -L "$2" ]; then echo "skip: $2 already exists and is not this repo's link" >&2; return; fi
	ln -s "$1" "$2" && echo "linked: $2"
}

for dir in "$repo"/skills/*/ "$@"; do
	dir=${dir%/}; case "$dir" in /*) ;; *) dir="$repo/$dir" ;; esac
	[ -f "$dir/SKILL.md" ] || { echo "skip: $dir has no SKILL.md" >&2; continue; }
	link "$dir" "$home/skills/$(basename "$dir")"
done
link "$repo/agents" "$home/agents/xtack"
link "$repo/rules" "$home/rules/xtack"
mkdir -p "$home/hooks" && link "$repo/hooks" "$home/hooks/xtack"
grep -q no-ai-attribution "$home/settings.json" 2>/dev/null ||
	echo "warn: the no-AI-attribution hook is not in $home/settings.json; see README (Atribuição)" >&2

for l in "$home"/skills/*; do
	[ -L "$l" ] && [ ! -e "$l" ] && echo "warn: dangling link $l (skill removed or renamed? delete it)" >&2
done
exit 0
