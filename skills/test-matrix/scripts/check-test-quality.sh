#!/usr/bin/env bash
# Gate a change's test suite against its case matrix.
#
# Usage, from the target repository's root:
#   check-test-quality.sh --matrix <tsv> --base <ref> --test-cmd <command>
#                         [--base-lcov <file> --head-lcov <file>]
#
# Fails (exit 1) when:
#   MATRIX     the matrix is malformed or lacks a happy, invalid, limit, or error row
#   MISSING    a matrix row names a test file or test name that does not exist
#   NO-ASSERT  a test the matrix names, or any test in a changed test file, asserts nothing
#   MOCK-ONLY  such a test asserts only on mock calls, and no `effect` row names it
#   COVERAGE   line coverage of a changed source file fell from the base lcov to the head lcov
#   SUITE      the test command exits non-zero
# Reports without failing:
#   UNCHECKED   a test file in a language this script cannot read
#   UNMEASURED  no lcov pair was given
# Exit 2 on a usage error.
#
# Assertion and mock detection is a line heuristic for JS/TS, Python, and Go.
# An assertion hidden in a helper whose name has no assert, expect, check, or
# verify in it reads as no assertion.
set -uo pipefail

usage() {
	sed -n '4,6p' "$0" >&2
	exit 2
}

matrix="" base="" test_cmd="" base_lcov="" head_lcov=""
while [ "$#" -gt 0 ]; do
	case "$1" in
	--matrix) matrix="${2:-}"; shift 2 ;;
	--base) base="${2:-}"; shift 2 ;;
	--test-cmd) test_cmd="${2:-}"; shift 2 ;;
	--base-lcov) base_lcov="${2:-}"; shift 2 ;;
	--head-lcov) head_lcov="${2:-}"; shift 2 ;;
	*) usage ;;
	esac
done
[ -n "$matrix" ] && [ -n "$base" ] && [ -n "$test_cmd" ] || usage
[ -f "$matrix" ] || { echo "matrix not found: $matrix" >&2; exit 2; }
if [ -n "$base_lcov$head_lcov" ] && { [ ! -f "$base_lcov" ] || [ ! -f "$head_lcov" ]; }; then
	echo "--base-lcov and --head-lcov go together and must both exist" >&2
	exit 2
fi
merge_base="$(git merge-base "$base" HEAD 2>/dev/null)" || { echo "cannot resolve merge base with $base" >&2; exit 2; }

fails=0
fail() { printf 'FAIL %-9s %s\n' "$1" "$2"; fails=$((fails + 1)); }
note() { printf '%-14s %s\n' "$1" "$2"; }

# Per-language patterns. Bracket forms ([(], [.]) keep them valid in both grep -E and awk.
family() {
	case "$1" in
	*.js | *.jsx | *.mjs | *.cjs | *.ts | *.tsx | *.mts | *.cts) echo js ;;
	*.py) echo py ;;
	*.go) echo go ;;
	*) echo "" ;;
	esac
}
set_patterns() {
	case "$1" in
	js)
		BOUND='^[[:space:]]*(it|test|describe|beforeEach|afterEach|beforeAll|afterAll|before|after)([.][A-Za-z]+)*[[:space:]]*[(]'
		TEST='^[[:space:]]*(it|test)([.](only|skip|each|concurrent|failing))*[[:space:]]*[(`]'
		ASSERT='(^|[^A-Za-z0-9_])(expect|assert|check|verify)[A-Za-z0-9_]*[.(]|[.]should[^A-Za-z0-9_]|[^A-Za-z0-9_]t[.](is|not|deepEqual|true|false|throws|throwsAsync|snapshot)[(]|[.](rejects|resolves)[.]|toThrow'
		MOCK='toHaveBeenCalled|toBeCalled|toHaveBeenLastCalledWith|toHaveBeenNthCalledWith|toHaveReturned|[.]called(With|Once|Twice)?|callCount|sinon[.]assert|[.]mock[.](calls|callCount|results)'
		;;
	py)
		BOUND='^[[:space:]]*((async[[:space:]]+)?def|class)[[:space:]]'
		TEST='^[[:space:]]*(async[[:space:]]+)?def[[:space:]]+test'
		ASSERT='(^|[^A-Za-z0-9_])assert([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])(assert|check|verify|expect)[A-Za-z0-9_]*[(]|pytest[.]raises|pytest[.]warns|self[.]assert[A-Za-z]*[(]|self[.]fail[(]'
		MOCK='assert_called|assert_any_call|assert_has_calls|assert_not_called|assert_awaited|call_count|call_args|mock_calls|method_calls'
		;;
	go)
		BOUND='^func[[:space:]]'
		TEST='^func[[:space:]]+Test[A-Za-z0-9_]*[[:space:]]*[(]'
		ASSERT='[^A-Za-z0-9_]t[.](Error|Errorf|Fatal|Fatalf|Fail|FailNow)[(]|(^|[^A-Za-z0-9_])(assert|require)[.]|cmp[.]Diff|(^|[^A-Za-z0-9_])(assert|check|verify|expect)[A-Za-z0-9_]*[(]t[,)]|EXPECT[(][)]|AssertExpectations|AssertCalled|AssertNumberOfCalls'
		MOCK='EXPECT[(][)]|AssertExpectations|AssertCalled|AssertNotCalled|AssertNumberOfCalls|[.]Calls([^A-Za-z0-9_]|$)'
		;;
	esac
}

# Print "start end is_test" for each block in a file: a block runs from one
# boundary line to the line before the next. Python blocks end at the first
# non-blank line indented no deeper than the def.
blocks() {
	BOUND="$BOUND" TEST="$TEST" FAM="$2" awk '
		function ind(s) { match(s, /^[ \t]*/); return RLENGTH }
		function flush(e) { if (s) print s, e, t; s = 0 }
		{
			if (ENVIRON["FAM"] == "py" && s && NR > s && $0 !~ /^[ \t]*$/ && $0 !~ /^[ \t]*[)\]}]/ && ind($0) <= si) flush(NR - 1)
			else if (ENVIRON["FAM"] != "py" && $0 ~ ENVIRON["BOUND"]) flush(NR - 1)
			if ($0 ~ ENVIRON["BOUND"] && !(ENVIRON["FAM"] == "py" && s)) { s = NR; si = ind($0); t = ($0 ~ ENVIRON["TEST"]) ? 1 : 0 }
		}
		END { flush(NR) }
	' "$1"
}

# Classify one block: ok, no-assert, or mock-only. Comment lines are ignored.
classify() {
	local body asserts values
	body="$(sed -n "$2,$3p" "$1" | grep -Ev '^[[:space:]]*(//|#|/?[*])')"
	asserts="$(printf '%s\n' "$body" | grep -E "$ASSERT")"
	if [ -z "$asserts" ]; then echo no-assert; return; fi
	values="$(printf '%s\n' "$asserts" | grep -Ev "$MOCK")"
	if [ -z "$values" ]; then echo mock-only; else echo ok; fi
}

# --- Matrix -----------------------------------------------------------------
rows="$(awk -F'\t' 'NR > 1 && $0 !~ /^[ \t]*(#|$)/ {
	for (i = 1; i <= 9; i++) printf "%s%s", ($i == "" ? "-" : $i), (i < 9 ? "\037" : "\n")
}' "$matrix")"
[ -n "$rows" ] || fail MATRIX "no case rows in $matrix"

declare -A seen_category=() effect_block=() checked_block=() named_key=()
named_tests=()
while IFS=$'\037' read -r id category technique case expected layer test status note_text; do
	[ -n "$id" ] || continue
	case "$category" in happy | invalid | limit | error) seen_category[$category]=1 ;; *) fail MATRIX "$id: category '$category' is not happy, invalid, limit, or error" ;; esac
	case "$layer" in unit | integration | contract | e2e | -) ;; *) fail MATRIX "$id: layer '$layer' is not unit, integration, contract, or e2e" ;; esac
	[ "$case" != - ] && [ "$expected" != - ] || fail MATRIX "$id: case and expected must both be filled"
	case "$status" in
	out) [ "$note_text" != - ] || fail MATRIX "$id: an out row needs a note saying why" ;;
	test | effect)
		if [ "$test" = - ] || [[ "$test" != *::* ]]; then fail MATRIX "$id: test must be path::name"; continue; fi
		named_tests+=("$id"$'\037'"$test"$'\037'"$status")
		;;
	*) fail MATRIX "$id: status '$status' is not test, effect, or out" ;;
	esac
done <<<"$rows"
for c in happy invalid limit error; do
	[ -n "${seen_category[$c]:-}" ] || fail MATRIX "no '$c' row; add one, or an out row with the reason"
done

# Resolve each named test to its block.
for entry in "${named_tests[@]}"; do
	IFS=$'\037' read -r id test status <<<"$entry"
	file="${test%%::*}" name="${test#*::}"
	if [ ! -f "$file" ]; then fail MISSING "$id: file $file does not exist"; continue; fi
	line="$(grep -nF -- "$name" "$file" | head -1 | cut -d: -f1)"
	if [ -z "$line" ]; then fail MISSING "$id: no test named '$name' in $file"; continue; fi
	fam="$(family "$file")"
	if [ -z "$fam" ]; then note UNCHECKED "$id: $file (assertions not read for this language)"; continue; fi
	set_patterns "$fam"
	block="$(blocks "$file" "$fam" | awk -v l="$line" '$3 == 1 && $1 <= l && l <= $2 { print $1, $2; exit }')"
	if [ -z "$block" ]; then fail MISSING "$id: '$name' in $file is not inside a test"; continue; fi
	key="$file:${block%% *}"
	named_key[$key]="$id"
	[ "$status" = effect ] && effect_block[$key]=1
done

# --- Test blocks: the named ones and every test in a changed test file -------
changed="$( { git diff --name-only --diff-filter=AMR "$merge_base"; git ls-files --others --exclude-standard; } | sort -u)"
test_path_re='(^|/)(tests?|__tests__|spec)/|[.](test|spec)[.][cm]?[jt]sx?$|(^|/)test_[^/]*[.]py$|_test[.](py|go)$'
changed_tests="$(printf '%s\n' "$changed" | grep -E "$test_path_re")"

check_file() {
	local file="$1" fam start end is_test key label kind
	fam="$(family "$file")"
	[ -n "$fam" ] || { note UNCHECKED "$file (assertions not read for this language)"; return; }
	set_patterns "$fam"
	while read -r start end is_test; do
		[ "$is_test" = 1 ] || continue
		key="$file:$start"
		[ -z "${checked_block[$key]:-}" ] || continue
		checked_block[$key]=1
		if [ -n "${only_named:-}" ] && [ -z "${named_key[$key]:-}" ]; then continue; fi
		label="${named_key[$key]:+${named_key[$key]}: }$file:$start $(sed -n "${start}p" "$file" | sed 's/^[[:space:]]*//' | cut -c1-60)"
		kind="$(classify "$file" "$start" "$end")"
		case "$kind" in
		no-assert) fail NO-ASSERT "$label" ;;
		mock-only) [ -n "${effect_block[$key]:-}" ] || fail MOCK-ONLY "$label (mark the row effect only when the outside call is the behavior)" ;;
		esac
	done < <(blocks "$file" "$fam")
}
while IFS= read -r f; do [ -n "$f" ] && [ -f "$f" ] && check_file "$f"; done <<<"$changed_tests"
only_named=1
for key in "${!named_key[@]}"; do check_file "${key%:*}"; done

# --- Coverage of changed source files -----------------------------------------
lcov_lines() { # print "found hit" for the record whose SF ends with the path
	REL="$2" awk -F: '
		/^SF:/ { sf = substr($0, 4); on = (sf == ENVIRON["REL"] || substr(sf, length(sf) - length(ENVIRON["REL"])) == "/" ENVIRON["REL"]) }
		on && /^LF:/ { lf += $2; haslf = 1 }
		on && /^LH:/ { lh += $2 }
		on && /^DA:/ { split($2, a, ","); da++; if (a[2] > 0) dh++ }
		/^end_of_record/ { on = 0 }
		END { if (haslf) print lf + 0, lh + 0; else if (da) print da, dh + 0 }
	' "$1"
}
if [ -z "$base_lcov" ]; then
	note UNMEASURED "coverage: no --base-lcov/--head-lcov given"
else
	while IFS= read -r f; do
		[ -n "$f" ] || continue
		b="$(lcov_lines "$base_lcov" "$f")"
		[ -n "$b" ] || continue
		h="$(lcov_lines "$head_lcov" "$f")"
		if [ -z "$h" ]; then fail COVERAGE "$f: in the base lcov, absent from the head lcov"; continue; fi
		read -r bf bh <<<"$b"; read -r hf hh <<<"$h"
		if [ "$bf" -gt 0 ] && [ "$hf" -gt 0 ] && [ $((hh * bf)) -lt $((bh * hf)) ]; then
			fail COVERAGE "$f: $bh/$bf lines at base, $hh/$hf at head"
		else
			note COVERAGE "$f: $bh/$bf lines at base, $hh/$hf at head"
		fi
	done < <(printf '%s\n' "$changed" | grep -Ev "$test_path_re")
fi

# --- Suite --------------------------------------------------------------------
log="$(mktemp)"
if bash -c "$test_cmd" >"$log" 2>&1; then
	note PASS "suite: $test_cmd"
else
	fail SUITE "$test_cmd exited non-zero; last lines:"
	tail -n 20 "$log" | sed 's/^/    /'
fi
rm -f "$log"

echo "$fails failing check(s)"
[ "$fails" -eq 0 ]
