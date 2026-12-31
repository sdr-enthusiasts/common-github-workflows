#!/usr/bin/env bash
#
# Self-test for check-build-needed.sh.
#
# The script decides whether a pull request's image build runs at all, and its
# worst failure is silent: a wrongly skipped build reports success. So most
# cases below assert that something still builds, and each also checks the reason
# given, so that a case cannot pass because an unrelated rule fired first.
#
# Every case runs in a throwaway repository under mktemp, on a merge commit
# shaped like GitHub's test merge. No real checkout is read or changed.
#
# Usage: test_fixtures/run-build-needed-selftest.sh
# Requires: bash and git (no docker, no network).

set -uo pipefail

work=""
trap '[[ -z "$work" ]] || rm -rf -- "$work"' EXIT

CHECK="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.github/actions/check-build-needed/check-build-needed.sh"

# Ignore the machine's git configuration, and any repository a calling git hook
# points at.
while IFS= read -r name; do
	unset "$name"
done < <(compgen -e GIT_)
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=selftest GIT_AUTHOR_EMAIL=selftest@example.invalid
export GIT_COMMITTER_NAME=selftest GIT_COMMITTER_EMAIL=selftest@example.invalid

work="$(mktemp -d)" || exit 1
export GIT_CEILING_DIRECTORIES="$work"
mkdir "$work/repo" "$work/not-a-repo"
cd "$work/repo" || exit 1

rc_overall=0
pass() { printf '\033[0;32mok\033[0m    %s\n' "$*"; }
bad() {
	printf '\033[0;31mFAIL\033[0m  %s\n' "$*"
	rc_overall=1
}
setup_failed() {
	echo "self-test setup failed at line $1" >&2
	exit 1
}

# start: begin a pull request branch from main.
start() { git checkout -q -B pr main || setup_failed "${BASH_LINENO[0]}"; }

# finish: commit whatever changed and build the test merge into main.
finish() {
	git add -A || setup_failed "${BASH_LINENO[0]}"
	git diff --cached --quiet || git commit -qm change || setup_failed "${BASH_LINENO[0]}"
	head="$(git rev-parse HEAD)"
	git checkout -q -B merged main || setup_failed "${BASH_LINENO[0]}"
	git merge -q --no-ff -m merge pr >/dev/null || setup_failed "${BASH_LINENO[0]}"
}

# Defaults a case may override by prefixing the call with an assignment.
event=pull_request
push=false
file=./Dockerfile
workflow_ref=owner/repo/.github/workflows/test_build.yaml@refs/pull/1/merge

run_check() {
	: >"$work/output"
	out="$(IGNORE_PATHS="$patterns" GITHUB_EVENT_NAME="$event" PUSH_ENABLED="$push" \
		BUILD_FILE="$file" PR_HEAD_SHA="$head" GITHUB_REPOSITORY=owner/repo \
		GITHUB_WORKFLOW_REF="$workflow_ref" GITHUB_OUTPUT="$work/output" "$CHECK" 2>&1)"
	rc=$?
}

# expect <true|false> <reason regex> <name> [pattern...]
expect() {
	local want="$1" want_re="$2" name="$3" patterns out rc
	shift 3
	patterns="$(printf '%s\n' "$@")"
	run_check
	if [[ $rc -ne 0 ]]; then
		bad "$name: exited $rc"
	elif [[ "$(<"$work/output")" != "build_needed=$want" ]]; then
		bad "$name: expected build_needed=$want, got '$(<"$work/output")'"
	elif ! grep -Eq "^build_needed=$want: .*($want_re)" <<<"$out"; then
		bad "$name: right answer, but the reason did not match /$want_re/"
	else
		pass "$name"
		return
	fi
	printf '%s\n' "$out"
}
builds() { expect true "$@"; }
skips() { expect false "every changed file is ignored" "$@"; }

# refuse <reason regex> <pattern>: must fail and decide nothing.
refuse() {
	local want_re="$1" patterns="$2" out rc
	run_check
	if [[ $rc -eq 0 || -s "$work/output" ]]; then
		bad "pattern '$patterns': expected a refusal"
	elif ! grep -Eq "$want_re" <<<"$out"; then
		bad "pattern '$patterns': refused, but the reason did not match /$want_re/"
	else
		pass "refuses '$patterns'"
		return
	fi
	printf '%s\n' "$out"
}

git init -q -b main . || setup_failed "$LINENO"
mkdir -p docs/img rootfs src/nested .github/workflows
for path in README.md docs/a.md docs/img/b.png rootfs/r.md flake.lock flake.nix \
	Dockerfile Dockerfile.other .dockerignore src/nested/.dockerignore \
	Dockerfile.other.dockerignore .github/workflows/test_build.yaml \
	.github/workflows/lint.yaml src/main.c "src/ü odd.c"; do
	echo "$path" >"$path"
done
echo "at sign" >.github/workflows/t@1.yml
ln -s Dockerfile Dockerfile.link
# A submodule whose changes the repository asks git to hide.
mkdir sub
printf '[submodule "sub"]\n\tpath = sub\n\turl = ./sub\n\tignore = all\n' >.gitmodules
git add -A
git update-index --add --cacheinfo "160000,$(printf '1%.0s' {1..40}),sub" || setup_failed "$LINENO"
git commit -qm base || setup_failed "$LINENO"

echo "Skips:"
start
echo new >flake.lock
finish
skips "flake.lock only" flake.lock
skips "indented patterns, comments and blank lines" '# lock file' '' $'  flake.lock\t'
start
echo new >docs/a.md
echo new >docs/img/b.png
finish
skips "directory glob" 'docs/**'
skips "bare directory" docs
skips "directory with a trailing slash" docs/
start
echo new >README.md
echo new >rootfs/r.md
finish
skips "**/ matches the root and below" '**/*.md'
start
git rm -q docs/a.md
finish
skips "deleting only ignored files" 'docs/**'
start
git mv docs/a.md docs/c.md
finish
skips "renaming within an ignored directory" 'docs/**'

echo "Builds because a file is not ignored:"
outside="files outside"
start
echo new >rootfs/r.md
finish
builds "$outside" "*.md matches the root only" '*.md'
start
echo new >flake.lock
echo new >src/main.c
finish
builds "$outside" "ignored and other files together" flake.lock
start
git rm -q src/main.c
finish
builds "$outside" "deleting only a source file" 'docs/**' '**/*.md'
start
git mv src/main.c docs/main.c
finish
builds "$outside" "moving a source file into an ignored directory" 'docs/**'
start
chmod +x src/main.c
git update-index --chmod=+x src/main.c
finish
builds "$outside" "mode change" 'docs/**'
start
echo new >"src/ü odd.c"
finish
builds "$outside" "file name with a space and non-ASCII" 'docs/**'
start
echo new >src/main.c
git commit -qam code
echo new >flake.lock
finish
builds "$outside" "ignored commit on top of a code commit" flake.lock
start
echo new >FLAKE.LOCK
finish
builds "$outside" "patterns are case-sensitive" flake.lock

start
echo new >flake.lock
git add -A
git update-index --cacheinfo "160000,$(printf '2%.0s' {1..40}),sub" || setup_failed "$LINENO"
git commit -qm submodule || setup_failed "$LINENO"
finish
builds "$outside" "submodule bump hidden by .gitmodules" flake.lock

echo "Builds because the file is never ignored:"
never="Dockerfile, a .dockerignore or the calling workflow"
start
echo new >Dockerfile
finish
builds "$never" "the Dockerfile, as ./Dockerfile" '**'
file=Dockerfile builds "$never" "the Dockerfile, as Dockerfile" '**'
file=Dockerfile.other skips "another image's Dockerfile" '**'
file=Dockerfile.link builds "not a regular file" "a symlinked Dockerfile" '**'
file=../Dockerfile builds "not a regular file" "a Dockerfile outside the repository" '**'
file=src/../Dockerfile builds "not a regular file" "a Dockerfile path that is not normalised" '**'
file="" builds "not a regular file" "no Dockerfile path" '**'
start
echo new >.github/workflows/t@1.yml
finish
workflow_ref=owner/repo/.github/workflows/t@1.yml@refs/pull/1/merge \
	builds "$never" "a calling workflow with @ in its name" '**'
for path in .dockerignore src/nested/.dockerignore Dockerfile.other.dockerignore .github/workflows/test_build.yaml; do
	start
	echo new >"$path"
	finish
	builds "$never" "$path" '**'
done
start
echo new >.github/workflows/lint.yaml
finish
skips "another workflow" '.github/**'
workflow_ref="" builds "calling workflow is unknown" "unknown calling workflow" '**'
start
git rm -q Dockerfile
finish
builds "not a regular file" "deleting the Dockerfile" '**'

echo "Merging the base branch into the pull request:"
start
echo new >flake.lock
git commit -qam lock
git checkout -q main
echo new >src/added.c
git add -A
git commit -qm "main moves on"
git checkout -q pr
git merge -q -m "merge main" main || setup_failed "$LINENO"
finish
skips "adds nothing to the pull request" flake.lock
git checkout -q main
echo newer >src/added.c
git commit -qam "main moves on again"
git checkout -q pr
finish
skips "nor does the base moving afterwards" flake.lock
start
echo new >src/main.c
git commit -qam code
git checkout -q main
echo new >docs/a.md
git commit -qam "main moves on"
git checkout -q pr
git merge -q -m "merge main" main || setup_failed "$LINENO"
finish
builds "$outside" "and does not hide the pull request's own change" 'docs/**'

echo "Builds because of the event or the state of the checkout:"
start
echo new >flake.lock.bak
finish
builds "no paths are ignored" "no patterns"
builds "no paths are ignored" "only comments and blank lines" '# flake.lock' '   '
for event in push workflow_dispatch merge_group pull_request_target repository_dispatch ""; do
	builds "not pull_request" "event '$event'" '**'
done
event=pull_request
for push in true True ""; do
	builds "would be pushed" "push_enabled '$push'" '**'
done
push=false
head="$(git rev-parse main)" builds "not the test merge" "HEAD merges some other commit" '**'
head="" builds "not the test merge" "no pull request head" '**'
git checkout -q --detach pr
builds "not a merge commit" "HEAD is the pull request's own commit" '**'
git clone -q --depth 1 --branch merged "file://$work/repo" "$work/shallow" || setup_failed "$LINENO"
cd "$work/shallow" || exit 1
builds "not a merge commit" "shallow clone" '**'
cd "$work/not-a-repo" || exit 1
builds "not a merge commit" "not a git repository" '**'
cd "$work/repo" || exit 1

start
echo new >src/main.c
git commit -qam code
git revert --no-edit HEAD >/dev/null || setup_failed "$LINENO"
finish
builds "changes no files" "a change and its revert" '**'

# Run from a subdirectory: patterns stay relative to the repository root.
start
echo new >flake.lock
finish
cd src || exit 1
skips "working directory below the root" flake.lock
cd .. || exit 1

# Adds the link to main, so from here on every case has it.
git checkout -q main
ln -s ../docs/a.md src/linked.dockerignore
git add -A
git commit -qm "link a .dockerignore"
start
echo linked >docs/a.md
finish
builds "is a symlink" "the target of a symlinked .dockerignore" 'docs/**'

# Last, because it breaks the repository: the base's tree goes missing, so git
# can resolve both parents but cannot compare them.
tree="$(git rev-parse 'HEAD^1^{tree}')"
rm -f ".git/objects/${tree:0:2}/${tree:2}"
builds "could not list the changed files" "git diff fails" '**'

echo "Refused patterns:"
refuse "negation" '!README.md'
refuse "leading /" /README.md
refuse "pathspec magic" ':(icase)readme.md'
refuse "path components never match" ./README.md
refuse "path components never match" docs/../README.md
refuse "whole path component" '**.md'
refuse "whole path component" 'docs/**.md'
event=workflow_dispatch refuse "whole path component" '**.md'

exit "$rc_overall"
