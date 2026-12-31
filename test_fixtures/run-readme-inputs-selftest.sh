#!/usr/bin/env bash
#
# Self-test for check-readme-inputs.sh.
#
# Breaks temporary copies of the real README and sdre.yml, one way at a time, and
# requires the check to fail for that reason and no other. A comparison that
# stopped finding anything to compare would otherwise look like a pass.
#
# Usage: test_fixtures/run-readme-inputs-selftest.sh
# Requires: the same tools as check-readme-inputs.sh.

set -uo pipefail

work=""
trap '[[ -z "$work" ]] || rm -rf -- "$work"' EXIT
work="$(mktemp -d)" || exit 1

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHECK="$root/test_fixtures/check-readme-inputs.sh"
readme="$work/README.md"
workflow="$work/sdre.yml"
rc_overall=0

pass() { printf '\033[0;32mok\033[0m    %s\n' "$*"; }
bad() {
	printf '\033[0;31mFAIL\033[0m  %s\n' "$*"
	rc_overall=1
}

reset() {
	cp "$root/README.md" "$readme" && cp "$root/.github/workflows/sdre.yml" "$workflow" || exit 1
}

edit_workflow() { yq -i "$1" "$workflow" || exit 1; }
edit_readme() { sed -i -E "$1" "$readme" || exit 1; }

# caught <name> <reason regex>: the edits since the last reset must be the only
# thing the check reports. Resets afterwards.
caught() {
	local name="$1" want_re="$2" out rc
	if cmp -s "$root/README.md" "$readme" && cmp -s "$root/.github/workflows/sdre.yml" "$workflow"; then
		bad "$name: the test changed nothing"
		return
	fi
	out="$("$CHECK" "$readme" "$workflow" 2>&1)"
	rc=$?
	if [[ $rc -eq 0 ]]; then
		bad "$name: the check passed"
	elif [[ "$(grep -c '^::error' <<<"$out")" -ne 1 ]] || ! grep -Eq "^::error.*($want_re)" <<<"$out"; then
		bad "$name: expected exactly one error matching /$want_re/"
	else
		pass "$name"
		reset
		return
	fi
	printf '%s\n' "$out"
	reset
}

reset
if out="$("$CHECK" "$readme" "$workflow" 2>&1)"; then
	pass "unmodified copies: $out"
else
	bad "the check fails on the real files, so the cases below prove nothing"
	printf '%s\n' "$out"
	exit 1
fi

inputs=.on.workflow_call.inputs

echo "Drift:"
edit_workflow "$inputs.selftest_added = {\"type\": \"string\", \"required\": false}"
caught "input added without documenting it" "'selftest_added' is an input of sdre.yml but is not in the table"
edit_workflow "del($inputs.push_enabled)"
caught "documented input removed from the workflow" "'push_enabled' is documented, but sdre.yml has no such input"
edit_readme '/^\| .push_enabled. /d'
caught "row removed from the table" "'push_enabled' is an input of sdre.yml but is not in the table"
edit_workflow "$inputs.push_enabled.required = true"
caught "required flag flipped to true" "'push_enabled' says required is false, but it is true"
edit_workflow "$inputs.ghcr_repo.required = false"
caught "required flag flipped to false" "'ghcr_repo' says required is true, but it is false"
edit_workflow "$inputs.push_enabled.default = true"
caught "default changed" "'push_enabled' says the default is 'false', but it is 'true'"
edit_workflow "$inputs.ghcr_repo.default = \"x\""
caught "default added" "'ghcr_repo' says the default is '', but it is 'x'"
edit_readme 's/^(\| .push_enabled. .*)$/\1\n\1/'
caught "input listed twice" "'push_enabled' is listed twice"

echo "Nothing to compare, or not readable:"
edit_readme '/^\| Input /,/^$/d'
caught "no table" "has no input table"
edit_readme '/^\| Input /,/^$/{/^\| `/d}'
caught "table without rows" "the input table has no rows"
edit_workflow "$inputs = {}"
caught "workflow without inputs" "has no workflow_call inputs"
edit_workflow 'del(.on.workflow_call)'
caught "not a reusable workflow" "has no workflow_call inputs"
printf 'on: [\n' >"$workflow"
caught "workflow that is not YAML" "cannot read the inputs"
rm "$workflow"
caught "missing workflow" "cannot read the inputs"
rm "$readme"
caught "missing README" "cannot read .*README.md"
edit_readme 's/^(\| .push_enabled. .*)\|[^|]*\|$/\1|/'
caught "row with a column missing" "expected a row with four columns"
edit_readme 's/^\| .push_enabled. /| push_enabled /'
caught "input name without backticks" "is not an input name in backticks"
edit_readme '/^\| .push_enabled. /s/.false.  \|/yes      |/'
caught "Required that is not true or false" "Required must be"
edit_readme '/^\| .docker_build_context. /s/ [^ ]\.[^ ] / . /'
caught "default without backticks" "Default must be empty or in backticks"
edit_readme 's/^\| Input (.*) Required /| Input \1 Optional /'
caught "different columns" "the columns must be"
printf '\n| Input | Description |\n| ----- | ----------- |\n| a     | b           |\n' >>"$readme"
caught "a second input table" "more than one input table"

exit "$rc_overall"
