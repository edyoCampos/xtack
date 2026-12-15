#!/usr/bin/env bash
# Self-test for check-test-quality.sh. Each case builds a throwaway git repo,
# runs the gate, and checks its exit code and the tag it must print.
# Usage: selftest.sh   (exit 1 if any case disagrees)
set -uo pipefail

gate="$(cd "$(dirname "$0")" && pwd)/check-test-quality.sh"
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT
failed=0
TAB=$'\t'

# A repo whose base commit has src/ship.js and no tests.
new_repo() {
	local dir="$root/$1"
	mkdir -p "$dir/src" "$dir/test"
	cd "$dir" || exit 1
	git init -q -b main
	git config user.email selftest@example.invalid
	git config user.name selftest
	printf 'export const shipping = (total) => (total > 200 ? 0 : 20);\n' >src/ship.js
	git add -A && git commit -qm base
	git switch -qc change
}

# matrix <rows...>: write matrix.tsv outside the repo, one row per argument.
matrix() {
	{
		printf 'id\tcategory\ttechnique\tcase\texpected\tlayer\ttest\tstatus\tnote\n'
		for r in "$@"; do printf '%s\n' "$r"; done
	} >"$root/$name.tsv"
}

full_rows() {
	matrix \
		"TM-1${TAB}happy${TAB}ep${TAB}total 350${TAB}0${TAB}unit${TAB}test/ship.test.js::free above 200${TAB}test${TAB}" \
		"TM-2${TAB}limit${TAB}bva${TAB}total 200${TAB}20${TAB}unit${TAB}test/ship.test.js::charges at exactly 200${TAB}test${TAB}" \
		"TM-3${TAB}invalid${TAB}ep${TAB}total -1${TAB}RangeError${TAB}unit${TAB}test/ship.test.js::rejects negative${TAB}test${TAB}" \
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
EOF
}

run_case() { # run_case <name> <expected exit> <expected tag or -> <gate args...>
	local want_rc="$1" want_tag="$2" out rc
	shift 2
	out="$(cd "$root/$name" && "$gate" --matrix "$root/$name.tsv" --base main "$@" 2>&1)"
	rc=$?
	if [ "$rc" -ne "$want_rc" ] || { [ "$want_tag" != - ] && ! grep -q -- "$want_tag" <<<"$out"; }; then
		printf 'FAIL %s: exit %s (want %s), tag %s\n%s\n' "$name" "$rc" "$want_rc" "$want_tag" "$(sed 's/^/    /' <<<"$out")"
		failed=$((failed + 1))
	else
		printf 'ok   %s\n' "$name"
	fi
}

name=good; new_repo $name; good_js; full_rows
run_case 0 "PASS" --test-cmd true

name=missing-category; new_repo $name; good_js
matrix "TM-1${TAB}happy${TAB}ep${TAB}total 350${TAB}0${TAB}unit${TAB}test/ship.test.js::free above 200${TAB}test${TAB}"
run_case 1 "FAIL MATRIX    no 'limit' row" --test-cmd true

name=missing-test; new_repo $name; good_js; full_rows
sed -i 's/charges at exactly 200/charges somewhere/' test/ship.test.js
run_case 1 "FAIL MISSING   TM-2" --test-cmd true

name=no-assert; new_repo $name; good_js; full_rows
cat >>test/ship.test.js <<'EOF'

test('runs without crashing', () => {
  shipping(10);
});
EOF
run_case 1 "FAIL NO-ASSERT test/ship.test.js:17" --test-cmd true

name=mock-only; new_repo $name; good_js; full_rows; notify_py
run_case 1 "FAIL MOCK-ONLY tests/test_notify.py:3" --test-cmd true

name=mock-effect; new_repo $name; good_js
notify_py; full_rows
printf 'TM-5\terror\tstate\tcarrier gets the quote\tcalled once with 10\tunit\ttests/test_notify.py::test_notifies_carrier\teffect\t\n' >>"$root/$name.tsv"
run_case 0 "PASS" --test-cmd true

name=go-no-assert; new_repo $name; good_js; full_rows
cat >ship_test.go <<'EOF'
package ship

func TestShipping(t *testing.T) {
	_ = Shipping(10)
}

func TestShippingFree(t *testing.T) {
	if got := Shipping(350); got != 0 {
		t.Errorf("got %d", got)
	}
}
EOF
run_case 1 "FAIL NO-ASSERT ship_test.go:3" --test-cmd true

name=coverage-drop; new_repo $name; good_js; full_rows
printf 'SF:%s/src/ship.js\nLF:10\nLH:10\nend_of_record\n' /elsewhere >"$root/base.lcov"
printf 'SF:%s/src/ship.js\nLF:10\nLH:8\nend_of_record\n' "$PWD" >"$root/head.lcov"
echo '// touched' >>src/ship.js
run_case 1 "FAIL COVERAGE  src/ship.js: 10/10 lines at base, 8/10 at head" --test-cmd true --base-lcov "$root/base.lcov" --head-lcov "$root/head.lcov"

name=suite-red; new_repo $name; good_js; full_rows
run_case 1 "FAIL SUITE" --test-cmd false

name=unmeasured; new_repo $name; good_js; full_rows
run_case 0 "UNMEASURED" --test-cmd true

echo "$failed case(s) failed"
[ "$failed" -eq 0 ]
