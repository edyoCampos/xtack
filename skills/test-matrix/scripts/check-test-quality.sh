#!/usr/bin/env bash
# Gate a change's test suite against its case matrix.
#
# Usage, from the target repository's root:
#   check-test-quality.sh --matrix <tsv> --base <ref> --test-cmd <command>
#                         [--base-lcov <file> --head-lcov <file>]
#
# --test-cmd is the project's own test command, in a mode that prints each
# test's name (node --test, pytest -v, go test -v ./..., jest --verbose).
#
# Exit 1 when any check fails:
#   MATRIX     malformed matrix, or no happy, invalid, limit, or error row
#   MISSING    a row names a test file or test that does not exist
#   NOT-RUN    a row's test name never appears in the suite's output
#   SKIPPED    a row's test appears in the output only as skipped or todo
#   NO-ASSERT  a named test, or a test this change added or edited, asserts nothing
#   MOCK-ONLY  such a test asserts only on mock calls, and no `effect` row names it
#   COVERAGE   line coverage of a changed source file fell from base to head lcov
#   SUITE      the test command exits non-zero
#   DIRTY      the working tree differs from HEAD (the gate judges what is committed)
# Exit 3 when nothing fails but some test file is UNCHECKED: its language is
# not one this script reads, so its assertions need a review by hand.
# Exit 2 on a usage error. Exit 0 otherwise. UNMEASURED lines never fail.
#
# Reading assertions is a line heuristic for JS/TS, Python, and Go in their
# common styles. An assertion hidden in a helper whose name does not start with
# assert, expect, check, or verify reads as no assertion.
# Not read: mocha's pending marker (`- title`), titles built from a format
# (`it.each`, `parametrize`), and the class part of a Python `Class::test` name.
set -uo pipefail

if [ "${BASH_VERSINFO[0]:-0}" -lt 4 ]; then
	echo "needs bash 4 or newer (macOS ships 3.2; install a newer bash)" >&2
	exit 2
fi

usage() {
	sed -n '4,6p' "$0" >&2
	exit 2
}

matrix="" base="" test_cmd="" base_lcov="" head_lcov=""
while [ "$#" -gt 0 ]; do
	[ "$#" -ge 2 ] || usage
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
gitq() { git -c core.quotePath=false "$@"; }

fails=0 unchecked=0
fail() { printf 'FAIL %-9s %s\n' "$1" "$2"; fails=$((fails + 1)); }
note() { printf '%-14s %s\n' "$1" "$2"; }
unchecked_note() { note UNCHECKED "$1 (assertions not read for this language)"; unchecked=$((unchecked + 1)); }

# awk: whether a line holds ENVIRON["NAME"] whole: not inside a longer identifier,
# and not followed by more lowercase words of a longer title. Sets hit to its position.
HAS_AWK='function has(s,   n, i, off, b, rest) {
	n = ENVIRON["NAME"]; off = 0
	while ((i = index(substr(s, off + 1), n)) > 0) {
		i += off; b = substr(s, i - 1, 1); rest = substr(s, i + length(n))
		if ((i == 1 || b !~ /[A-Za-z0-9_]/) && rest !~ /^[A-Za-z0-9_]/ && rest !~ /^[ \t]+[a-z]/) { hit = i; return 1 }
		off = i
	}
	return 0
}'

family() {
	case "$1" in
	*.js | *.jsx | *.mjs | *.cjs | *.ts | *.tsx | *.mts | *.cts) echo js ;;
	*.py) echo py ;;
	*.go) echo go ;;
	*) echo "" ;;
	esac
}

# Per-language patterns. Bracket forms ([(], [.]) keep them valid in both grep -E and awk.
# BOUND starts any block, TEST starts a test, ASSERT marks an assertion, MOCK an
# assertion about mock calls.
set_patterns() {
	case "$1" in
	js)
		BOUND='^[[:space:]]*(await[[:space:]]+)?(it|test|describe|context|suite|Deno[.]test|t[.]test|beforeEach|afterEach|beforeAll|afterAll|before|after)([.][A-Za-z]+)*[[:space:]]*[(`]'
		TEST='^[[:space:]]*(await[[:space:]]+)?(it|test|Deno[.]test|t[.]test)([.](only|skip|todo|each|concurrent|failing|fixme))*[[:space:]]*[(`]'
		ASSERT='(^|[^A-Za-z0-9_$])expect[(].*[)][.][A-Za-z]|(^|[^A-Za-z0-9_$])expect[A-Z_][A-Za-z0-9_]*[(]|(^|[^A-Za-z0-9_$])assert([A-Z_][A-Za-z0-9_]*)?[.(]|(^|[^A-Za-z0-9_$])(check|verify)([A-Z_][A-Za-z0-9_]*)?[(]|[.]should([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_$])t[.](is|not|ok|notOk|equal|same|strictSame|deepEqual|true|false|throws|rejects|resolves|match|has|error|fail|snapshot|like|assert)[A-Za-z]*[(]|toThrow'
		MOCK='toHaveBeenCalled|toBeCalled|toHaveBeenLastCalledWith|toHaveBeenNthCalledWith|toHaveReturned|[.]called(With|Once|Twice|Thrice)?([^A-Za-z0-9_]|$)|callCount|sinon[.]assert|[.]mock[.](calls|callCount|results)'
		;;
	py)
		BOUND='^[[:space:]]*((async[[:space:]]+)?def|class)[[:space:]]'
		TEST='^[[:space:]]*(async[[:space:]]+)?def[[:space:]]+test'
		ASSERT='(^|[^A-Za-z0-9_])assert([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_.])(assert|check|verify|expect)(_[A-Za-z0-9_]*)?[(]|pytest[.](raises|warns|fail)[(]|self[.](assert[A-Za-z]*|fail[A-Za-z]*)[(]|[.]assert_[A-Za-z_]+[(]'
		MOCK='assert_called|assert_any_call|assert_has_calls|assert_not_called|assert_awaited|[.]called([^A-Za-z0-9_]|$)|call_count|call_args|mock_calls|method_calls|await_count|await_args'
		;;
	go)
		BOUND='^(func|var[[:space:]]+_[[:space:]]*=)[[:space:]]|^[[:space:]]*(It|Describe|Context|When|BeforeEach|AfterEach|t[.]Run|s[.]Run)[(]'
		TEST='^func[[:space:]]+([(][^)]*[)][[:space:]]+)?(Test|Fuzz)[A-Za-z0-9_]*[[:space:]]*[(]|^[[:space:]]*(It|t[.]Run|s[.]Run)[(]'
		ASSERT='[^A-Za-z0-9_](t|b|f)[.](Error|Errorf|Fatal|Fatalf|Fail|FailNow)[(]|(^|[^A-Za-z0-9_])(assert|require)[.]|cmp[.]Diff|(^|[^A-Za-z0-9_])(assert|check|verify|expect)[A-Z_][A-Za-z0-9_]*[(]|(^|[^A-Za-z0-9_])(s|c|is|qt|suite)[.](Require[(][)][.])?(Assert|Check|Equal|Equalf|NotEqual|True|False|Nil|NotNil|NoError|NoErr|Error|ErrorIs|ErrorContains|Len|Contains|Empty|NotEmpty|Zero|Panics|Eventually)[(]|Require[(][)][.][A-Z]|(^|[^A-Za-z0-9_.])(Expect|Eventually|Consistently|Ω)[(].*[)][.](To|NotTo|ToNot|Should|ShouldNot)[(]|suite[.]Run[(]|RunSpecs[(]|EXPECT[(][)]|AssertExpectations|AssertCalled|AssertNumberOfCalls'
		MOCK='EXPECT[(][)]|AssertExpectations|AssertCalled|AssertNotCalled|AssertNumberOfCalls|[.]Calls([^A-Za-z0-9_]|$)'
		;;
	esac
}

# Print "start end is_test" per block, trailing blank lines left out. A block ends at the first later
# non-blank line indented no deeper than its start: a closing line (`})`, `}`)
# belongs to it in JS and Go, and in Python a closing bracket continues a
# def's signature. Lines inside a multi-line string, and comment lines, never end
# a block. A test that holds deeper tests with literal names (subtests) is a
# container, not a test; a subtest named at run time (a table-driven loop) is
# part of its test. A Python def nested in a test is part of the test.
blocks() {
	BOUND="$BOUND" TEST="$TEST" FAM="$2" awk '
		function ind(s) { match(s, /^[ \t]*/); return RLENGTH }
		function flush(e) { if (s) print s, e, t; s = 0 }
		{
			py = (ENVIRON["FAM"] == "py")
			wasin = instr
			q = py ? gsub(/"""|\047\047\047/, "&") : gsub(/`/, "&")
			if (q % 2) instr = !instr
			if (wasin) { if ($0 !~ /^[ \t]*$/) lastnb = NR; next }
			if ($0 ~ /^[ \t]*(#|\/\/)/) next
			closing = ($0 ~ /^[ \t]*[)\]}]/)
			if (s && NR > s && $0 !~ /^[ \t]*$/ && ind($0) <= si) {
				if (py) { if (!closing) flush(lastnb) }
				else if (closing) { flush(NR); next }
				else flush(lastnb)
			}
			dyn = (s && t && ind($0) > si && $0 ~ ENVIRON["TEST"] && $0 !~ /[(][ \t]*["\047`]/)
			if (!dyn && $0 ~ ENVIRON["BOUND"]) {
				if (s && t && py) next
				if (s && t && ind($0) > si && $0 ~ ENVIRON["TEST"]) t = 0
				flush(lastnb); s = NR; si = ind($0); t = ($0 ~ ENVIRON["TEST"]) ? 1 : 0
			}
			if ($0 !~ /^[ \t]*$/) lastnb = NR
		}
		END { flush(lastnb) }
	' "$1"
}

# blocks, parsed once per file. Call set_patterns for the file's family first.
declare -A blocks_cache=()
file_blocks() {
	[ -n "${blocks_cache[$1]+x}" ] || blocks_cache[$1]="$(blocks "$1" "$2")"
	printf '%s\n' "${blocks_cache[$1]}"
}

# First line that starts a test and holds the name, or that holds the name
# right after such a line (a title wrapped onto its own line). The name must
# not be part of a longer identifier.
find_test_line() {
	NAME="$2" TEST="$TEST" awk "$HAS_AWK"'
		prev && $0 ~ /^[ \t]*["\047`]/ && has($0) { print NR; exit }
		{ prev = 0 }
		$0 ~ ENVIRON["TEST"] { if (has($0)) { print NR; exit } prev = 1 }
	' "$1"
}

# Lines of a block as logical statements: an assertion (or an `expect(`) whose parentheses stay
# open is joined with the lines that close it, and a line starting with `.`
# joins the line before it. Comment lines are dropped.
statements() {
	sed -n "$2,$3p" "$1" | ASSERT="$ASSERT" awk '
		function emit(l) { if (l ~ /^[ \t]*[.]/ && pend != "") pend = pend " " l; else { if (pend != "") print pend; pend = l } }
		/^[ \t]*(\/\/|#|\/?\*)/ { next }
		{
			o = gsub(/[(]/, "(", $0); c = gsub(/[)]/, ")", $0)
			if (buf != "") { buf = buf " " $0; depth += o - c; if (depth <= 0) { emit(buf); buf = "" } ; next }
			if (($0 ~ ENVIRON["ASSERT"] || $0 ~ /(^|[^A-Za-z0-9_$.])(expect|Expect|Eventually|Consistently)[(]/) && o > c) { buf = $0; depth = o - c; next }
			emit($0)
		}
		END { if (buf != "") emit(buf); if (pend != "") print pend }
	'
}

classify() {
	local asserts values
	asserts="$(statements "$1" "$2" "$3" | grep -E "$ASSERT")"
	if [ -z "$asserts" ]; then echo no-assert; return; fi
	values="$(printf '%s\n' "$asserts" | grep -Ev "$MOCK")"
	if [ -z "$values" ]; then echo mock-only; else echo ok; fi
}

# --- The gate judges what will be sent: the committed tree -------------------
dirty="$(gitq status --porcelain --untracked-files=normal | head -n 5)"
[ -z "$dirty" ] || fail DIRTY "commit or clean the working tree first; it differs from HEAD: $(tr '\n' ' ' <<<"$dirty")"

# --- Suite: run first, its output proves which named tests ran ----------------
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
suite_ok=1
bash -c "$test_cmd" >"$log" 2>&1 || suite_ok=0

# --- Matrix -----------------------------------------------------------------
header="$(head -n 1 "$matrix" | tr -d '\r')"
[ "$header" = "$(printf 'id\tcategory\ttechnique\tcase\texpected\tlayer\ttest\tstatus\tnote')" ] ||
	fail MATRIX "first line must be the template header (references/matrix-template.tsv)"
rows="$(awk -F'\t' '{ sub(/\r$/, "") } NR > 1 && $0 !~ /^[ \t]*(#|$)/ {
	for (i = 1; i <= 9; i++) { v = $i; gsub(/^[ \t]+|[ \t]+$/, "", v); printf "%s%s", (v == "" ? "-" : v), (i < 9 ? "\037" : "\n") }
}' "$matrix")"
[ -n "$rows" ] || fail MATRIX "no case rows in $matrix"

declare -A seen_category=() effect_block=() named_key=() named_file=()
named_tests=()
while IFS=$'\037' read -r id category technique case expected layer test status note_text; do
	[ -n "$id" ] || continue
	case "$category" in happy | invalid | limit | error) seen_category[$category]=1 ;; *) fail MATRIX "$id: category '$category' is not happy, invalid, limit, or error" ;; esac
	[ "$technique" != - ] || fail MATRIX "$id: technique is empty"
	[ "$case" != - ] && [ "$expected" != - ] || fail MATRIX "$id: case and expected must both be filled"
	case "$status" in
	out) [ "$note_text" != - ] || fail MATRIX "$id: an out row needs a note saying why" ;;
	test | effect)
		case "$layer" in unit | integration | contract | e2e) ;; *) fail MATRIX "$id: layer '$layer' is not unit, integration, contract, or e2e" ;; esac
		if [ "$test" = - ] || [[ "$test" != *::* ]]; then fail MATRIX "$id: test must be path::name"; continue; fi
		named_tests+=("$id"$'\037'"$test"$'\037'"$status")
		;;
	*) fail MATRIX "$id: status '$status' is not test, effect, or out" ;;
	esac
done <<<"$rows"
[ "${#named_tests[@]}" -gt 0 ] || fail MATRIX "every row is out; a behavior change needs at least one test row"
for c in happy invalid limit error; do
	[ -n "${seen_category[$c]:-}" ] || fail MATRIX "no '$c' row; add one, or an out row with the reason"
done

# A name ran when some output line holds it; it was skipped when every such line
# says so outside the name. Go's `=== RUN` lines precede the result and are not one.
ran_state() {
	NAME="$1" awk "$HAS_AWK"'
		has($0) {
			l = substr($0, 1, hit - 1) substr($0, hit + length(ENVIRON["NAME"]))
			if (l ~ /^[ \t]*=== (RUN|PAUSE|CONT|NAME)[ \t]/) next
			seen = 1
			if (tolower(l) !~ /(^|[^a-z0-9_])(skip|skipped|todo|pending|xfail|xfailed)([^a-z0-9_]|$)/) ran = 1
		}
		END { print (ran ? "ran" : seen ? "skipped" : "absent") }
	' "$log"
}

check_ran() { # check_ran <id> <name>
	local state
	state="$(ran_state "$2")"
	[ "$state" = absent ] && [[ "$2" == *" "* ]] && state="$(ran_state "${2// /_}")"
	case "$state" in
	absent) fail NOT-RUN "$1: '$2' is not in the output of the test command (use a mode that prints test names)" ;;
	skipped) fail SKIPPED "$1: '$2' appears in the test output only as skipped or todo" ;;
	esac
}

# Resolve each named test to its block, and check that it ran.
for entry in "${named_tests[@]}"; do
	IFS=$'\037' read -r id test status <<<"$entry"
	file="${test%%::*}" name="${test#*::}"
	file="${file#./}"
	src_name="${name##*::}"
	if [ ! -f "$file" ]; then fail MISSING "$id: file $file does not exist"; continue; fi
	fam="$(family "$file")"
	if [ -z "$fam" ]; then
		if grep -qF -- "$src_name" "$file"; then check_ran "$id" "$name"; else fail MISSING "$id: no '$src_name' in $file"; fi
		unchecked_note "$id: $file"
		continue
	fi
	set_patterns "$fam"
	line="$(find_test_line "$file" "$src_name")"
	if [ -z "$line" ]; then fail MISSING "$id: no test named '$src_name' in $file"; continue; fi
	block="$(file_blocks "$file" "$fam" | awk -v l="$line" '$1 <= l && l <= $2 { print $1, $2, $3; exit }')"
	if [ -z "$block" ] || [ "${block##* }" != 1 ]; then fail MISSING "$id: '$src_name' in $file is not a test the gate can read"; continue; fi
	check_ran "$id" "$name"
	key="$file:${block%% *}"
	named_key[$key]="$id"
	named_file[$file]=1
	[ "$status" = effect ] && effect_block[$key]=1
done

# --- Assertions: named tests, and tests this change added or edited ----------
changed_status="$( { gitq diff --name-status -M --diff-filter=AMR "$merge_base"; gitq ls-files --others --exclude-standard | sed 's/^/A\t/'; } )"
data_re='[.](json|ya?ml|toml|txt|md|snap|csv|tsv|xml|html?|css|svg|png|jpe?g|gif|webp|lock|pyc|pyo|map|env|ini|cfg|sql|gz|zip|bin)$|(^|/)__pycache__/'
test_path_re='(^|/)(tests?|__tests__|spec)/|[.](test|spec)[.][cm]?[jt]sx?$|(^|/)test_[^/]*[.]py$|_test[.](py|go)$'

# Changed line ranges of a file against the merge base, "start end" per line.
changed_ranges() { # changed_ranges <path> <path at the merge base>
	if ! git ls-files --error-unmatch -- "$1" >/dev/null 2>&1 || ! git cat-file -e "$merge_base:$2" 2>/dev/null; then
		echo "1 999999999"; return
	fi
	gitq diff -U0 -M "$merge_base" -- "$2" "$1" | awk '/^@@/ {
		split($3, p, ","); s = substr(p[1], 2); n = (p[2] == "" ? 1 : p[2])
		print s, (n == 0 ? s : s + n - 1)
	}'
}

# Judge each test block of a file that the matrix names or this change touched.
check_file() { # check_file <file> [its path at the merge base, when this change touched it]
	local file="$1" fam start end is_test key label kind ranges="" touched rs re first
	fam="$(family "$file")"
	if [ -z "$fam" ]; then
		grep -qiE "$data_re" <<<"$file" || unchecked_note "$file"
		return
	fi
	set_patterns "$fam"
	[ -n "${2:-}" ] && ranges="$(changed_ranges "$file" "$2")"
	while read -r start end is_test; do
		[ "$is_test" = 1 ] || continue
		key="$file:$start"
		if [ -z "${named_key[$key]:-}" ]; then
			touched=0
			while read -r rs re; do
				[ -n "$rs" ] && [ "$rs" -le "$end" ] && [ "$re" -ge "$start" ] && { touched=1; break; }
			done <<<"$ranges"
			[ "$touched" = 1 ] || continue
		fi
		first="$(sed -n "${start}p" "$file")"
		first="${first#"${first%%[![:space:]]*}"}"
		label="${named_key[$key]:+${named_key[$key]}: }$file:$start ${first:0:60}"
		kind="$(classify "$file" "$start" "$end")"
		case "$kind" in
		no-assert) fail NO-ASSERT "$label" ;;
		mock-only) [ -n "${effect_block[$key]:-}" ] || fail MOCK-ONLY "$label (mark the row effect only when the outside call is the behavior)" ;;
		esac
	done < <(file_blocks "$file" "$fam")
}
declare -A changed_test=() judge_files=()
while IFS=$'\t' read -r st p1 p2; do
	f="${p2:-$p1}"
	[ -n "$f" ] && [ -f "$f" ] && [[ $f =~ $test_path_re ]] && changed_test[$f]="$p1"
done <<<"$changed_status"
for f in "${!changed_test[@]}" "${!named_file[@]}"; do judge_files[$f]=1; done
for f in "${!judge_files[@]}"; do check_file "$f" "${changed_test[$f]:-}"; done

# --- Coverage of changed source files -----------------------------------------
lcov_lines() { # "found hit" for the path: its exact SF record, else the one SF ending in /path; "ambiguous" if several
	REL="$2" awk -F: '
		/^SF:/ { sf = substr($0, 4); sub(/\r$/, "", sf); r = ENVIRON["REL"]
			cur = (sf == r) ? "exact" : (substr(sf, length(sf) - length(r)) == "/" r) ? sf : "" }
		cur != "" && /^LF:/ { lf[cur] += $2; haslf[cur] = 1 }
		cur != "" && /^LH:/ { lh[cur] += $2 }
		cur != "" && /^DA:/ { split($2, a, ","); da[cur]++; if (a[2] > 0) dh[cur]++; seen[cur] = 1 }
		cur != "" && /^(LF|LH):/ { seen[cur] = 1 }
		/^end_of_record/ { cur = "" }
		END {
			k = ""
			if ("exact" in seen) k = "exact"
			else { n = 0; for (x in seen) { n++; k = x } if (n > 1) { print "ambiguous"; exit } }
			if (k == "") exit
			if (haslf[k]) print lf[k] + 0, lh[k] + 0; else print da[k] + 0, dh[k] + 0
		}
	' "$1"
}
if [ -z "$base_lcov" ]; then
	note UNMEASURED "coverage: no --base-lcov/--head-lcov given"
else
	while IFS=$'\t' read -r st p1 p2; do
		[ -n "$p1" ] || continue
		old="$p1" new="${p2:-$p1}"
		[[ $new =~ $test_path_re ]] && continue
		b="$(lcov_lines "$base_lcov" "$old")"
		h="$(lcov_lines "$head_lcov" "$new")"
		if [ "$b" = ambiguous ] || [ "$h" = ambiguous ]; then
			note UNMEASURED "$new: several lcov records end with this path; write SF paths relative to the repo root"
		elif [ -z "$b" ] && [ -z "$h" ]; then
			note UNMEASURED "$new: in neither lcov (its SF paths must be repo-relative or absolute)"
		elif [ -z "$b" ]; then
			read -r hf hh <<<"$h"; note COVERAGE "$new: not in the base lcov, $hh/$hf at head"
		elif [ -z "$h" ]; then
			fail COVERAGE "$new: in the base lcov, absent from the head lcov"
		else
			read -r bf bh <<<"$b"; read -r hf hh <<<"$h"
			if [ "$bf" -gt 0 ] && [ "$hf" -gt 0 ] && [ $((hh * bf)) -lt $((bh * hf)) ]; then
				fail COVERAGE "$new: $bh/$bf lines at base, $hh/$hf at head"
			else
				note COVERAGE "$new: $bh/$bf lines at base, $hh/$hf at head"
			fi
		fi
	done <<<"$changed_status"
fi

# --- Suite result ---------------------------------------------------------------
if [ "$suite_ok" = 1 ]; then
	note PASS "suite: $test_cmd"
else
	fail SUITE "$test_cmd exited non-zero; last lines:"
	tail -n 20 "$log" | sed 's/^/    /'
fi

echo "$fails failing check(s), $unchecked unchecked file(s)"
[ "$fails" -eq 0 ] || exit 1
[ "$unchecked" -eq 0 ] || exit 3
exit 0
