#!/usr/bin/env bash
# Self-test for check-test-quality.sh. Each case builds a throwaway git repo,
# commits its change, runs the gate, and checks the exit code and the line the
# gate must print. Usage: selftest.sh   (exit 1 if any case disagrees)
set -uo pipefail

gate="$(cd "$(dirname "$0")" && pwd)/check-test-quality.sh"
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
failed=0
TAB=$'\t'
# A fake runner that prints the names of the tests that ran, as a verbose runner does.
RAN="printf '%s\n' 'ok free above 200' 'ok charges at exactly 200' 'ok rejects negative'"

new_repo() { # new_repo <name>: base commit with src/ship.js, then branch "change"
	name="$1"
	local dir="$root/$name"
	mkdir -p "$dir/src" "$dir/test"
	cd "$dir" || exit 1
	git init -q -b main
	git config user.email selftest@example.invalid
	git config user.name selftest
	printf 'export const shipping = (total) => (total > 200 ? 0 : 20);\n' >src/ship.js
	git add -A && git commit -qm base
	git switch -qc change
}

matrix() { # matrix <rows...>: header plus one row per argument
	{
		printf 'id\tcategory\ttechnique\tcase\texpected\tlayer\ttest\tstatus\tnote\n'
		for r in "$@"; do printf '%s\n' "$r"; done
	} >"$root/$name.tsv"
}
row() { # row <id> <category> <test> [status]
	printf '%s\t%s\tep\tinput\toutput\tunit\t%s\t%s\t' "$1" "$2" "$3" "${4:-test}"
}
full_rows() {
	matrix \
		"$(row TM-1 happy 'test/ship.test.js::free above 200')" \
		"$(row TM-2 limit 'test/ship.test.js::charges at exactly 200')" \
		"$(row TM-3 invalid 'test/ship.test.js::rejects negative')" \
		"TM-4${TAB}error${TAB}error-guessing${TAB}carrier down${TAB}n/a${TAB}-${TAB}-${TAB}out${TAB}pure function, no I/O"
}

good_js() {
	cat >test/ship.test.js <<'EOF'
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { shipping } from '../src/ship.js';

test('free above 200', () => {
  assert.equal(shipping(350), 0);
});

test('charges at exactly 200', () => {
  assert.equal(shipping(200), 20);
});

test('rejects negative', () => {
  assert.throws(() => shipping(-1), RangeError);
});
EOF
}

notify_py() {
	mkdir -p tests
	cat >tests/test_notify.py <<'EOF'
from unittest.mock import Mock

def test_notifies_carrier():
    carrier = Mock()
    carrier.quote(10)
    carrier.quote.assert_called_once_with(10)

def test_quote_value():
    def fake(x):
        return x * 2
    assert fake(2) == 4

def test_flag_only():
    carrier = Mock()
    carrier.quote(10)
    assert carrier.quote.called
EOF
}

commit() { git add -A && git commit -qm change; }

check() { # check <exit> <line the output must hold, or -> <gate args...>; --test-cmd defaults to $RAN
	local want_rc="$1" want="$2" rc
	shift 2
	[[ " $* " == *" --test-cmd "* || "$*" == *--test-cmd ]] || set -- "$@" --test-cmd "$RAN"
	last_out="$(cd "$root/$name" && "$gate" --matrix "$root/$name.tsv" --base main "$@" 2>&1)"
	rc=$?
	if [ "$rc" -ne "$want_rc" ] || { [ "$want" != - ] && ! grep -qF -- "$want" <<<"$last_out"; }; then
		printf 'FAIL %s: exit %s (want %s), want line: %s\n%s\n' "$name" "$rc" "$want_rc" "$want" "$(sed 's/^/    /' <<<"$last_out")"
		failed=$((failed + 1))
	else
		printf 'ok   %s\n' "$name"
	fi
}
refute() { # refute <text>: the last check's output must not hold it
	if grep -qF -- "$1" <<<"$last_out"; then
		printf 'FAIL %s: output holds %s\n' "$name" "$1"; failed=$((failed + 1))
	fi
}

# --- Passing suites -------------------------------------------------------------
new_repo good; good_js; full_rows; commit
check 0 "PASS           suite"

new_repo mock-effect; good_js; notify_py; commit
full_rows
printf 'TM-5\terror\tstate\tcarrier quote\tcalled with 10\tunit\t./tests/test_notify.py::test_notifies_carrier\teffect\t\n' >>"$root/$name.tsv"
printf 'TM-6\terror\tstate\tcarrier quote\tcalled\tunit\ttests/test_notify.py::test_flag_only\teffect\t\n' >>"$root/$name.tsv"
check 0 "0 failing" --test-cmd "$RAN; echo test_notifies_carrier; echo test_flag_only"

new_repo legacy-untouched; good_js
printf "\ntest('module loads', () => {});\n" >>test/ship.test.js
git add -A && git commit -qm legacy && git branch -f main && git switch -q change
printf "\ntest('another good one', () => { assert.ok(shipping(1)); });\n" >>test/ship.test.js
commit; full_rows
check 0 "0 failing"

new_repo frameworks; good_js
cat >test/tap.test.js <<'EOF'
import t from 'tap';
t.test('tap equal', (t) => {
  t.equal(1, 1);
  t.end();
});
test('suite of subtests', async (t) => {
  await t.test('subtest with assertion', () => {
    assert.equal(shipping(1), 20);
  });
});
EOF
cat >ship_test.go <<'EOF'
package ship

func (s *ShipSuite) TestSuiteMethod() {
	s.Equal(20, Shipping(1))
}

func TestShipSuite(t *testing.T) {
	suite.Run(t, new(ShipSuite))
}

func TestTable(t *testing.T) {
	cases := []int{1, 2}
	for _, c := range cases {
		t.Run("case", func(t *testing.T) {
			is.Equal(Shipping(c), 20)
		})
	}
}
EOF
commit; full_rows
check 0 "0 failing"

# --- Failing suites: one per check ------------------------------------------------
new_repo missing-category; good_js; commit
matrix "$(row TM-1 happy 'test/ship.test.js::free above 200')"
check 1 "FAIL MATRIX    no 'limit' row"

new_repo all-out; good_js; commit
matrix "TM-1${TAB}happy${TAB}ep${TAB}x${TAB}y${TAB}-${TAB}-${TAB}out${TAB}why" "TM-2${TAB}limit${TAB}ep${TAB}x${TAB}y${TAB}-${TAB}-${TAB}out${TAB}why" \
	"TM-3${TAB}invalid${TAB}ep${TAB}x${TAB}y${TAB}-${TAB}-${TAB}out${TAB}why" "TM-4${TAB}error${TAB}ep${TAB}x${TAB}y${TAB}-${TAB}-${TAB}out${TAB}why"
check 1 "FAIL MATRIX    every row is out"

new_repo crlf; good_js; commit
full_rows; sed -i 's/pure function, no I\/O//; s/$/\r/' "$root/$name.tsv"
check 1 "FAIL MATRIX    TM-4: an out row needs a note"

new_repo missing-test; good_js
sed -i 's/charges at exactly 200/charges at exactly 2000/' test/ship.test.js
commit; full_rows
check 1 "FAIL MISSING   TM-2: no test named 'charges at exactly 200'"

new_repo name-in-comment; good_js
sed -i "s/test('rejects negative', () => {/test('other', () => {\n  \/\/ TODO: rejects negative/" test/ship.test.js
commit; full_rows
check 1 "FAIL MISSING   TM-3"

new_repo not-run; good_js; commit; full_rows
check 1 "FAIL NOT-RUN   TM-3" --test-cmd "printf '%s\n' 'free above 200' 'charges at exactly 200'"

new_repo skipped; good_js; commit; full_rows
check 1 "FAIL SKIPPED   TM-3" --test-cmd "printf '%s\n' 'free above 200' 'charges at exactly 200' '﹣ rejects negative # SKIP'"

new_repo no-assert; good_js
printf "\ntest('runs without crashing', () => {\n  shipping(10);\n});\n" >>test/ship.test.js
commit; full_rows
check 1 "FAIL NO-ASSERT test/ship.test.js:17"

new_repo helper-after; good_js
printf "\ntest('no check here', () => {\n  shipping(10);\n});\n\nfunction assertCharged(x) {\n  assert.equal(x, 20);\n}\n" >>test/ship.test.js
commit; full_rows
check 1 "FAIL NO-ASSERT test/ship.test.js:17"

new_repo prefix-names; good_js
printf "\ntest('calls checkout', () => {\n  checkout(shipping(1));\n  expect(shipping(2));\n});\n" >>test/ship.test.js
commit; full_rows
check 1 "FAIL NO-ASSERT test/ship.test.js:17"

new_repo mock-only; good_js; notify_py; commit; full_rows
check 1 "FAIL MOCK-ONLY tests/test_notify.py:3"
check 1 "FAIL MOCK-ONLY tests/test_notify.py:13"
refute "tests/test_notify.py:8"

new_repo mock-multiline; good_js
printf "\ntest('sends once', () => {\n  assert.deepEqual(\n    send.mock.calls[0].arguments,\n    [1],\n  );\n});\n" >>test/ship.test.js
commit; full_rows
check 1 "FAIL MOCK-ONLY test/ship.test.js:17"

new_repo py-class; good_js; mkdir -p tests
printf 'import unittest\n\nclass TestShip(unittest.TestCase):\n    def test_free(self):\n        self.assertEqual(1, 1)\n\n    def test_noassert(self):\n        x = 1\n' >tests/test_cls.py
commit; full_rows
printf 'TM-5\thappy\tep\tx\ty\tunit\ttests/test_cls.py::TestShip::test_free\ttest\t\n' >>"$root/$name.tsv"
check 1 "FAIL NO-ASSERT tests/test_cls.py:7" --test-cmd "$RAN; echo tests/test_cls.py::TestShip::test_free PASSED"
refute "TM-5"

new_repo go-subtest; good_js
printf 'package ship\n\nfunc TestFee(t *testing.T) {\n\tt.Run("free above 200", func(t *testing.T) {\n\t\t_ = Fee(350)\n\t})\n\tt.Run("charges", func(t *testing.T) {\n\t\tif Fee(1) != 20 {\n\t\t\tt.Fatal("x")\n\t\t}\n\t})\n}\n' >fee_test.go
commit; full_rows
check 1 "FAIL NO-ASSERT fee_test.go:4"

new_repo accented-path; good_js
printf "import { test } from 'node:test';\ntest('nothing', () => {\n  shipping(1);\n});\n" >test/ação.test.js
commit; full_rows
check 1 "FAIL NO-ASSERT test/ação.test.js:2"

new_repo coverage-drop; good_js
echo '// touched' >>src/ship.js
commit; full_rows
printf 'SF:/elsewhere/src/ship.js\nLF:10\nLH:10\nend_of_record\n' >"$root/base.lcov"
printf 'SF:%s/src/ship.js\nLF:10\nLH:8\nend_of_record\n' "$PWD" >"$root/head.lcov"
check 1 "FAIL COVERAGE  src/ship.js: 10/10 lines at base, 8/10 at head" --test-cmd "$RAN" --base-lcov "$root/base.lcov" --head-lcov "$root/head.lcov"

new_repo coverage-rename; good_js
git mv src/ship.js src/shipping.js && echo '// touched' >>src/shipping.js
commit; full_rows
printf 'SF:src/ship.js\nLF:10\nLH:10\nend_of_record\n' >"$root/base.lcov"
printf 'SF:src/shipping.js\nLF:11\nLH:2\nend_of_record\n' >"$root/head.lcov"
check 1 "FAIL COVERAGE  src/shipping.js: 10/10 lines at base, 2/11 at head" --test-cmd "$RAN" --base-lcov "$root/base.lcov" --head-lcov "$root/head.lcov"

new_repo coverage-ambiguous; good_js
echo '// touched' >>src/ship.js
commit; full_rows
printf 'SF:/r/pkg/a/src/ship.js\nLF:4\nLH:4\nend_of_record\nSF:/r/pkg/b/src/ship.js\nLF:8\nLH:3\nend_of_record\n' >"$root/base.lcov"
cp "$root/base.lcov" "$root/head.lcov"
check 0 "UNMEASURED     src/ship.js: several lcov records" --test-cmd "$RAN" --base-lcov "$root/base.lcov" --head-lcov "$root/head.lcov"

new_repo coverage-unmatched; good_js
echo '// touched' >>src/ship.js
commit; full_rows
printf 'SF:other.js\nLF:1\nLH:1\nend_of_record\n' >"$root/base.lcov"
cp "$root/base.lcov" "$root/head.lcov"
check 0 "UNMEASURED     src/ship.js: in neither lcov" --test-cmd "$RAN" --base-lcov "$root/base.lcov" --head-lcov "$root/head.lcov"

new_repo dirty; good_js; commit; full_rows
echo '// mutant left behind' >>src/ship.js
check 1 "FAIL DIRTY"

new_repo suite-red; good_js; commit; full_rows
check 1 "FAIL SUITE" --test-cmd "$RAN; false"

new_repo unchecked-language; good_js
printf '#[test]\nfn charges() { let _ = ship(200); }\n' >test/ship.rs
commit; full_rows
check 3 "UNCHECKED      test/ship.rs"

new_repo data-files; good_js
mkdir -p tests/__pycache__ && printf '{}' >test/fixture.json && printf 'x' >tests/__pycache__/a.cpython-312.pyc
commit; full_rows
check 0 "0 failing check(s), 0 unchecked"

# --- Regressions from the code review ---------------------------------------------
new_repo go-skip-run-line; good_js; commit; full_rows
check 1 "FAIL SKIPPED   TM-3" --test-cmd "printf '%s\n' 'ok free above 200' 'ok charges at exactly 200' '=== RUN   rejects negative' '--- SKIP: rejects negative'"

new_repo skip-word-in-name; good_js; mkdir -p tests
printf "\ntest('skips blank rows', () => {\n  assert.equal(shipping(0), 20);\n});\n" >>test/ship.test.js
printf 'def test_add():\n    assert 1 + 1 == 2\n' >tests/test_todo.py
commit; full_rows
printf 'TM-5\thappy\tep\tx\ty\tunit\ttest/ship.test.js::skips blank rows\ttest\t\n' >>"$root/$name.tsv"
printf 'TM-6\thappy\tep\tx\ty\tunit\ttests/test_todo.py::test_add\ttest\t\n' >>"$root/$name.tsv"
check 0 "0 failing" --test-cmd "$RAN; echo '✔ skips blank rows (0.4ms)'; echo 'tests/test_todo.py::test_add PASSED'"

new_repo longer-title-source; good_js
sed -i "s/'rejects negative'/'rejects negative input'/" test/ship.test.js
commit; full_rows
check 1 "FAIL MISSING   TM-3" --test-cmd "printf '%s\n' 'ok free above 200' 'ok charges at exactly 200' 'ok rejects negative input'"

new_repo longer-title-output; good_js
printf "\ntest('rejects negative input', () => {\n  assert.throws(() => shipping(-2));\n});\n" >>test/ship.test.js
commit; full_rows
check 1 "FAIL NOT-RUN   TM-3" --test-cmd "printf '%s\n' 'ok free above 200' 'ok charges at exactly 200' '✔ rejects negative input (0.2ms)'"

new_repo multiline-expect; good_js
printf "\ntest('formatted expect', () => {\n  expect(\n    shipping(1),\n  ).toBe(20);\n});\n" >>test/ship.test.js
commit; full_rows
check 0 "0 failing"

new_repo column0-string; good_js; mkdir -p tests
cat >tests/test_parse.py <<'EOF'
def test_parse():
    text = """
a,b
1,2
"""
    assert text.count(",") == 2
EOF
cat >>test/ship.test.js <<'EOF'

test('template', () => {
  const t = `
row
`;
  assert.equal(t.trim(), 'row');
});
EOF
commit; full_rows
check 0 "0 failing"

new_repo rename-legacy; good_js
printf "import { test } from 'node:test';\ntest('module loads', () => {});\n" >test/legacy.test.js
git add -A && git commit -qm legacy && git branch -f main && git switch -q change
mkdir -p test/unit && git mv test/legacy.test.js test/unit/legacy.test.js
commit; full_rows
check 0 "0 failing"

new_repo go-table; good_js
cat >ship_test.go <<'EOF'
package ship

func TestTable(t *testing.T) {
	cases := []struct{ in, want int }{{1, 20}}
	for _, tc := range cases {
		t.Run(fmt.Sprint(tc.in), func(t *testing.T) {
			if Shipping(tc.in) != tc.want {
				t.Fatalf("got %d", Shipping(tc.in))
			}
		})
	}
}

func TestTableNoCheck(t *testing.T) {
	for _, n := range []int{1} {
		t.Run(fmt.Sprint(n), func(t *testing.T) {
			_ = Shipping(n)
		})
	}
}
EOF
commit; full_rows
printf 'TM-5\thappy\tep\tx\ty\tunit\tship_test.go::TestTable\ttest\t\n' >>"$root/$name.tsv"
check 1 "FAIL NO-ASSERT ship_test.go:14" --test-cmd "$RAN; echo '--- PASS: TestTable (0.00s)'"
refute "TM-5"

new_repo usage; good_js; commit; full_rows
check 2 - --test-cmd

echo "$failed case(s) failed"
[ "$failed" -eq 0 ]
