#!/usr/bin/env bash
#
# Decide whether a pull request can affect the image being built.
#
# Writes build_needed=true or build_needed=false to $GITHUB_OUTPUT. The answer
# is false only when it is certain that every file the pull request changes
# matches a pattern the caller declared irrelevant to its image. Any doubt means
# build: a needless build costs minutes, a wrongly skipped one hides a breakage
# behind a green check.
#
# Always builds when:
#   * no patterns are given
#   * the event is not pull_request, or the image would be pushed
#   * HEAD is not GitHub's test merge of this pull request
#   * the pull request changes nothing, or git cannot say what it changes
#   * it touches the Dockerfile being built, any .dockerignore, or the calling
#     workflow, even if a pattern matches them
#
# "The calling workflow" is the one that started the run, the only one GitHub
# names. A reusable workflow between it and sdre.yml is not recognised, so a
# caller nested that way must not ignore it.
#
# The comparison is HEAD^1..HEAD: the test merge against the base it was merged
# into. That is the pull request's whole net effect, so a docs-only commit on
# top of a code change still builds, and merging the base branch into the pull
# request adds nothing. Renames count as a delete plus an add, so moving a source
# file into an ignored directory builds.
#
# Input (environment):
#   IGNORE_PATHS   newline-separated patterns; blank lines and # lines skipped
#   PUSH_ENABLED   the workflow's push_enabled input
#   BUILD_FILE     the Dockerfile, relative to the repository root
#   PR_HEAD_SHA    github.event.pull_request.head.sha
#   GITHUB_EVENT_NAME, GITHUB_REPOSITORY, GITHUB_WORKFLOW_REF, GITHUB_OUTPUT
#                  set by the runner
#
# Fails only on a pattern that can never match what its author meant.

set -euo pipefail

decide() {
	echo "build_needed=$1: $2"
	if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
		echo "build_needed=$1" >>"$GITHUB_OUTPUT"
	fi
	exit 0
}

# File names come from the pull request, and the runner reads workflow commands
# from the log: "::command" at the start of a line, "##[command]" anywhere in it.
show() {
	local line
	while IFS= read -r line; do
		echo "  - ${line//'##['/'## ['}"
	done <<<"$1"
}

# is_regular_file <path>: whether HEAD has a regular file at exactly this path.
# git normalises the path it looks up, so compare the one it reports.
is_regular_file() {
	local entry
	entry="$(git ls-tree --full-tree HEAD -- "$1")" || return 1
	[[ "$entry" == "100"*" blob "* && "${entry#*$'\t'}" == "$1" ]]
}

die() {
	echo "::error title=build_ignore_paths::$*" >&2
	exit 1
}

check_pattern() {
	local pattern="$1" part
	local -a parts
	case "$pattern" in
	'!'*) die "'$pattern': negation is not supported; list only paths to ignore" ;;
	/*) die "'$pattern': patterns are already relative to the repository root; remove the leading /" ;;
	:*) die "'$pattern': git pathspec magic is not supported" ;;
	esac
	IFS=/ read -r -a parts <<<"$pattern"
	for part in "${parts[@]}"; do
		case "$part" in
		. | ..) die "'$pattern': '.' and '..' path components never match" ;;
		'**') ;;
		*'**'*) die "'$pattern': ** only spans directories as a whole path component; write **/*.md, not **.md" ;;
		esac
	done
}

excludes=()
while IFS= read -r line; do
	line="${line#"${line%%[![:space:]]*}"}"
	line="${line%"${line##*[![:space:]]}"}"
	[[ -z "$line" || "$line" == '#'* ]] && continue
	check_pattern "$line"
	excludes+=(":(top,exclude,glob)$line")
done <<<"${IGNORE_PATHS:-}"

[[ ${#excludes[@]} -gt 0 ]] || decide true "no paths are ignored"
[[ "${GITHUB_EVENT_NAME:-}" == pull_request ]] || decide true "the event is '${GITHUB_EVENT_NAME:-}', not pull_request"
[[ "${PUSH_ENABLED:-}" == false ]] || decide true "the image would be pushed"

# Parent 1 of the test merge is the base, parent 2 the pull request's head.
merged_head="$(git rev-parse --verify --quiet 'HEAD^2')" || decide true "HEAD is not a merge commit"
[[ "$merged_head" == "${PR_HEAD_SHA:-}" ]] || decide true "HEAD is not the test merge of this pull request"

changed() {
	git diff --no-renames --ignore-submodules=none --name-only 'HEAD^1' HEAD -- "$@"
}

all="$(changed ':(top)')" || decide true "git could not list the changed files"
[[ -n "$all" ]] || decide true "the pull request changes no files"
echo "Changed files:"
show "$all"

# The Dockerfile must be a regular file at exactly this path. Otherwise (a
# symlink, an unusual spelling, a deleted file) its changes cannot be tracked.
build_file="${BUILD_FILE:-}"
while [[ "$build_file" == ./* ]]; do
	build_file="${build_file#./}"
done
is_regular_file "$build_file" || decide true "'$build_file' is not a regular file in the repository"

# owner/repo/.github/workflows/x.yml@refs/... -> .github/workflows/x.yml
caller="${GITHUB_WORKFLOW_REF:-}"
caller="${caller#"${GITHUB_REPOSITORY:-}/"}"
caller="${caller%%@refs/*}"
is_regular_file "$caller" || decide true "the calling workflow is unknown"

# A symlinked .dockerignore takes its content from a file that may be ignored.
tree="$(git ls-tree -r --full-tree HEAD)" || decide true "git could not list the repository"
if grep -Eq '^120000 .*\.dockerignore"?$' <<<"$tree"; then
	decide true "a .dockerignore is a symlink"
fi

inputs="$(changed ":(top,literal)$build_file" ":(top,literal)$caller" ':(top,glob)**/*.dockerignore')" ||
	decide true "git could not list the changed files"
if [[ -n "$inputs" ]]; then
	echo "Never ignored:"
	show "$inputs"
	decide true "the Dockerfile, a .dockerignore or the calling workflow changed"
fi

remaining="$(changed ':(top)' "${excludes[@]}")" || decide true "git could not list the changed files"
if [[ -n "$remaining" ]]; then
	echo "Not ignored:"
	show "$remaining"
	decide true "files outside build_ignore_paths changed"
fi

echo "::notice title=Image build skipped::Every file this pull request changes matches build_ignore_paths."
decide false "every changed file is ignored"
