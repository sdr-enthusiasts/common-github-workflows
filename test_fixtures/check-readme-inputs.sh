#!/usr/bin/env bash
#
# Compare the README's input table with the inputs sdre.yml accepts.
#
# Callers rely on that table, and nothing else notices when it drifts: it once
# listed 15 inputs sdre.yml did not have and left out 13 that it did.
#
# Fails when an input is undocumented, a documented input does not exist, or a
# Required or Default cell is wrong. The workflow is the truth; correct the
# table. Finding nothing to compare (no table, no rows, no inputs) or a row that
# does not parse is a failure too, never a pass.
#
# What this does NOT check:
#   * Descriptions, in the table or in the workflow. An input whose description
#     is wrong passes.
#   * build_and_push_image.yml. The README has no table for it and points to the
#     file itself. If one is ever added, this fails because there are two input
#     tables, so that covering it is a decision rather than an oversight. A table
#     counts as one when its first column is Input or it has a Required column.
#   * The README's secrets table and the s6 action's README, which have other
#     columns.
#   * Whether the table is visible: one inside a comment or a code fence passes.
#   * The difference between no default and an empty one. Both are an empty cell.
#
# Usage: test_fixtures/check-readme-inputs.sh [<readme> <workflow>]
# Requires: bash, jq and yq (https://github.com/mikefarah/yq), all on GitHub's
# Ubuntu runners.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readme="${1:-$root/README.md}"
workflow="${2:-$root/.github/workflows/sdre.yml}"

problems=0
problem() {
	echo "::error title=README input table::$*"
	problems=$((problems + 1))
}
die() {
	problem "$*"
	exit 1
}

# --- What the workflow accepts ---------------------------------------------
json="$(yq -o=json '.on.workflow_call.inputs // {}' "$workflow")" || die "cannot read the inputs of $workflow"
unprintable="$(jq -r '
	to_entries[] | select(.value.default | tostring | test("[\u0000-\u001f]")) | .key
' <<<"$json")" || die "cannot read the inputs of $workflow"
[[ -z "$unprintable" ]] || die "a table cell cannot show the default of '${unprintable//$'\n'/, }': it has a line break or control character"
inputs="$(jq -r '
	to_entries[]
	| [.key, (.value.required // false), (if .value.default == null then "" else .value.default end)]
	| map(tostring) | join("\u001f")
' <<<"$json")" || die "cannot read the inputs of $workflow"
[[ -n "$inputs" ]] || die "$workflow has no workflow_call inputs"

declare -A required=() default=()
while IFS=$'\x1f' read -r name want_required want_default; do
	required["$name"]="$want_required"
	default["$name"]="$want_default"
done <<<"$inputs"

# --- What the README documents ---------------------------------------------
[[ -r "$readme" ]] || die "cannot read $readme"
# Quoting and emphasis are dropped first, so "> | **Input** |" is found as well.
headers="$(tr -d '>*`' <"$readme" |
	grep -niE '^[[:space:]]*\|?[[:space:]]*inputs?( names?)?[[:space:]]*\||\|[[:space:]]*required[[:space:]]*(\||$)')" || die "$readme has no input table"
[[ "$headers" != *$'\n'* ]] || die "$readme has more than one input table, and this check covers only one"
header_line="${headers%%:*}"

trim() {
	local text="$1"
	text="${text#"${text%%[![:space:]]*}"}"
	printf '%s' "${text%"${text##*[![:space:]]}"}"
}

# split <line>: put a four-column row's trimmed cells in $cells. An escaped pipe
# is text, not a column separator, so it is hidden while splitting.
cells=()
split() {
	local i cell row hidden=$'\x1e'
	row="$(trim "${1//'\|'/$hidden}")"
	[[ "$row" =~ ^\|([^|]*)\|([^|]*)\|([^|]*)\|([^|]*)\|$ ]] || return 1
	for i in 1 2 3 4; do
		cell="$(trim "${BASH_REMATCH[i]}")"
		cells[i - 1]="${cell//$hidden/|}"
	done
}

declare -A documented=()
number=$((header_line - 1))
ended=no
while IFS= read -r line || [[ -n "$line" ]]; do
	number=$((number + 1))
	where="$readme:$number"
	# A blank line ends the table. A row after it would show as plain text.
	if [[ -z "$(trim "$line")" ]]; then
		ended=yes
		continue
	elif [[ $ended == yes ]]; then
		[[ "$(trim "$line")" != '|'* ]] || die "$where: a blank line cuts this row off from the table"
		break
	fi
	split "$line" || die "$where: expected a row with four columns"

	if [[ $number -eq $header_line ]]; then
		[[ "${cells[*]}" == "Input Description Required Default" ]] ||
			die "$where: the columns must be Input, Description, Required and Default"
		continue
	elif [[ $number -eq $((header_line + 1)) ]]; then
		# Without this row GitHub does not show a table at all.
		[[ "${cells[*]}" =~ ^:?-+:?\ :?-+:?\ :?-+:?\ :?-+:?$ ]] || die "$where: expected the |---| row under the header"
		continue
	fi

	[[ "${cells[0]}" =~ ^\`([A-Za-z0-9_-]+)\`$ ]] || die "$where: '${cells[0]}' is not an input name in backticks"
	name="${BASH_REMATCH[1]}"
	[[ "${cells[2]}" =~ ^\`(true|false)\`$ ]] || die "$where: Required must be \`true\` or \`false\`, not '${cells[2]}'"
	got_required="${BASH_REMATCH[1]}"
	[[ -z "${cells[3]}" || "${cells[3]}" =~ ^\`([^\`]+)\`$ ]] || die "$where: Default must be empty or in backticks, not '${cells[3]}'"
	got_default="${cells[3]//\`/}"

	[[ -z "${documented[$name]:-}" ]] || problem "$where: '$name' is listed twice"
	documented["$name"]=yes

	if [[ -z "${required[$name]:-}" ]]; then
		problem "$where: '$name' is documented, but $(basename "$workflow") has no such input"
		continue
	fi
	[[ "$got_required" == "${required[$name]}" ]] ||
		problem "$where: '$name' says required is $got_required, but it is ${required[$name]}"
	[[ "$got_default" == "${default[$name]}" ]] ||
		problem "$where: '$name' says the default is '$got_default', but it is '${default[$name]}'"
done < <(tail -n "+$header_line" "$readme")

[[ ${#documented[@]} -gt 0 ]] || die "the input table has no rows"

while IFS=$'\x1f' read -r name _; do
	[[ -n "${documented[$name]:-}" ]] || problem "'$name' is an input of $(basename "$workflow") but is not in the table"
done <<<"$inputs"

if [[ $problems -gt 0 ]]; then
	exit 1
fi
echo "The table matches all ${#documented[@]} inputs of $(basename "$workflow")."
