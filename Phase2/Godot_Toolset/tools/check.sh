#!/usr/bin/env bash
#CHECK:
#	The gate the toolset passes before a push: the linter over the script this
#	work touches, and every test suite. One command, because a check that is easy
#	to forget is one that does not get run.
#
#	The lint is scoped to the work, not to the tree. It reads the script this
#	branch has changed against the base it will be merged into, and within those
#	files only the lines this branch added or changed: a one-line change in a
#	file someone else wrote is not a reason to read the rest of that file, or to
#	answer for it, and a file nobody has touched is not read at all. A file git
#	does not know is new, so all of it is this work.
#
#	The linter is gdtoolkit's gdlint, which is not a Godot tool and does not come
#	with the engine. The 3.x line of it is what parses Godot 3 script; 4.x parses
#	Godot 4. It is not always installed, so the script says how rather than
#	pretending the lint passed:
#
#	    pipx install gdtoolkit==3.6.0
#	    pipx inject gdtoolkit "setuptools<81"    # 3.6.0 imports pkg_resources
#
#	The rules are in Main/.gdlintrc, which gdlint finds by searching upward from
#	where it is run - so the lint runs from Main, where the script is, and the
#	tests do too.
#
#	Every suite runs under a timeout. A script that will not parse stops the run
#	before its quit, and an engine waiting for a frame that never comes looks
#	exactly like a slow test; a wait that long is a failure.
#
#	The engine's DRI_PRIME line is noise Godot prints by setting the variable
#	itself, so it is unset for the run.
#
#Usage: tools/check.sh [--no-lint] [--base <ref>]
#	The base is what the work is read against, origin/master by default, which is
#	what a pull request compares to. GDLINT=/path/to/gdlint and GODOT=/path/to
#	name the two tools, for a linter somewhere other than the path or an engine
#	that is not godot3.

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
MAIN="$HERE/../Main"
GODOT=${GODOT:-godot3}
GDLINT=${GDLINT:-$(command -v gdlint || true)}
BASE=${BASE:-origin/master}
TIMEOUT=300
RUN_LINT=1

while [ $# -gt 0 ]; do
	case "$1" in
		--no-lint) RUN_LINT=0 ;;
		--base) shift; BASE=${1:-} ;;
		--base=*) BASE=${1#--base=} ;;
		*) echo "unknown argument: $1" >&2; exit 2 ;;
	esac
	shift
done

exit_code=0
checks=0
failures=0

# --- lint -------------------------------------------------------------------

# The lines this work adds or changes in one tracked file, as numbers in the file
# as it stands now. Read from the diff's hunk headers: each names the first line
# and how many lines the hunk covers on the new side, and a hunk of none covers
# nothing (a deletion).
changed_lines() {
	(cd "$MAIN" && git diff -U0 "$BASE" -- "$1") | awk '
		/^@@/ {
			split($0, plus, "+")
			split(plus[2], spec, " ")
			split(spec[1], range, ",")
			start = range[1] + 0
			count = (range[2] == "" ? 1 : range[2] + 0)
			for (i = 0; i < count; i++) print start + i
		}'
}

# What gdlint has to say about one file, kept to the lines it was given. Asked of
# the file itself rather than of a listing of the tree, so what gdlint is told to
# read is exactly what the work touched.
#
# Python's warnings are turned off for the run. gdtoolkit 3.6.0 imports
# pkg_resources on its way in, and setuptools prints its notice about that on
# stderr before gdlint has said anything about the file: output that reads as
# gdlint's own and is not. On a file new to git every line of that output is kept,
# so the notice alone was reported as a problem with the file - a clean script
# counted as failing, with nothing above the count naming it.
lint_file() {
	local rel=$1
	local keep=$2
	local out said tmp
	out=$(cd "$MAIN" && PYTHONWARNINGS=ignore "$GDLINT" "$rel" 2>&1 | grep -v '^Success' | grep -v '^Failure:')
	if [ -z "$out" ]; then
		return 0
	fi
	# Every line of a file git does not know is this work, so all of what gdlint
	# says about it is reported.
	if [ -z "$keep" ]; then
		printf '%s\n' "$out"
		return 1
	fi
	tmp=$(mktemp)
	printf '%s\n' "$keep" > "$tmp"
	said=$(printf '%s\n' "$out" | awk -v list="$tmp" '
		BEGIN { while ((getline line < list) > 0) wanted[line + 0] = 1 }
		/Error:/ { split($0, parts, ":"); if (wanted[parts[2] + 0]) print }')
	rm -f "$tmp"
	if [ -n "$said" ]; then
		printf '%s\n' "$said"
		return 1
	fi
	return 0
}

run_lint() {
	if [ -z "$GDLINT" ]; then
		echo "gdlint is not on the path. Install it, or name it:"
		echo "    pipx install gdtoolkit==3.6.0 && pipx inject gdtoolkit 'setuptools<81'"
		echo "    GDLINT=~/.local/bin/gdlint tools/check.sh"
		echo "Run with --no-lint to check the tests alone."
		exit 2
	fi
	local prefix paths rel found=0 reported=0
	prefix=$(cd "$MAIN" && git rev-parse --show-prefix)
	paths=$(cd "$MAIN" && { git diff --name-only "$BASE" -- '*.gd'
		git ls-files --others --exclude-standard -- '*.gd'; } | sort -u)
	if [ -z "$paths" ]; then
		echo "nothing changed against $BASE: no script to lint"
		return 0
	fi
	for path in $paths; do
		rel=${path#$prefix}
		# A script this work deleted is nothing left to lint: it is in the diff
		# but not in the tree, and asking gdlint to read it reports the missing
		# file as a problem with the work.
		[ -e "$MAIN/$rel" ] || continue
		found=$((found + 1))
		local keep said
		if (cd "$MAIN" && git ls-files --error-unmatch -- "$rel" >/dev/null 2>&1); then
			keep=$(changed_lines "$rel")
			# Changed, but on no line: a mode change, or a rename.
			[ -z "$keep" ] && continue
		else
			# New to git, so every line of it is this work.
			keep=""
		fi
		said=$(lint_file "$rel" "$keep")
		if [ -n "$said" ]; then
			printf '%s\n' "$said"
			reported=$((reported + 1))
		fi
	done
	if [ "$reported" = "0" ]; then
		echo "clean: $found changed script(s), on the lines this work touched"
		return 0
	fi
	echo "$reported of $found changed script(s) report problems above"
	return 1
}

if [ "$RUN_LINT" = "1" ]; then
	echo "--- lint ---"
	run_lint || exit_code=1
fi

# --- tests ------------------------------------------------------------------

echo "--- tests ---"

# One suite: its name, then the arguments the engine is given for it. A suite is
# a scene unless it says otherwise, so the run is the project's own main loop and
# the script quits when it is done.
run_suite() {
	local name=$1
	shift
	local out
	out=$(cd "$MAIN" && DRI_PRIME= timeout "$TIMEOUT" "$GODOT" --no-window --path . "$@" 2>&1)
	local timed_out=$?
	local passed failed
	passed=$(printf '%s\n' "$out" | grep -c '^PASS')
	failed=$(printf '%s\n' "$out" | grep -c '^FAIL')
	checks=$((checks + passed + failed))
	failures=$((failures + failed))
	if [ "$timed_out" = "124" ]; then
		printf '%-20s HANG: no result within %ss - a script that does not parse\n' \
			"$name" "$TIMEOUT"
		printf '%s\n' "$out" | grep -E "SCRIPT ERROR|Parse Error" | head -5
		failures=$((failures + 1))
		exit_code=1
		return
	fi
	if [ "$failed" = "0" ] && [ "$passed" != "0" ]; then
		printf '%-20s ok: %s checks\n' "$name" "$passed"
		return
	fi
	printf '%-20s %s of %s checks failed\n' "$name" "$failed" "$((passed + failed))"
	printf '%s\n' "$out" | grep -E '^FAIL|SCRIPT ERROR' | sed 's/^/    /'
	exit_code=1
}

# The engine's own argument, for the suites that are scripts rather than scenes:
# a document is a document, and a document needs no screen.
ITEM_DOCUMENT="-s res://test_scripts/item_document_test.gd"
ITEM_SESSION="-s res://test_scripts/item_session_test.gd"
REGIONS_DOCUMENT="-s res://test_scripts/regions_document_test.gd"
REGIONS_MAP="-s res://test_scripts/regions_map_test.gd"
CONVERSATIONS="-s res://test_scripts/conversations_test.gd"
FLAGS="-s res://test_scripts/flags_test.gd"

for suite in settings_test ui_scale_test window_chrome_test wizard_test \
		current_module_test main_menu_test module_tree_test regions_editor_test \
		regions_canvas_test place_editor_test placement_editor_test \
		item_description_test module_editor_test creature_editor_test \
		conversations_editor_test flags_editor_test; do
	run_suite "$suite" "res://test_scripts/$suite.tscn"
done
# shellcheck disable=SC2086
run_suite item_document_test $ITEM_DOCUMENT
# shellcheck disable=SC2086
run_suite item_session_test $ITEM_SESSION
# shellcheck disable=SC2086
run_suite regions_document_test $REGIONS_DOCUMENT
# shellcheck disable=SC2086
run_suite regions_map_test $REGIONS_MAP
# shellcheck disable=SC2086
run_suite conversations_test $CONVERSATIONS
# shellcheck disable=SC2086
run_suite flags_test $FLAGS

echo "--- $checks checks, $failures failed ---"
exit "$exit_code"
