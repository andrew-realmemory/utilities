#!/bin/sh
# Fails if the company name appears in anything about to become public.
#
#   check-private-names.sh commits <rev-list args>   messages, paths, added lines
#   check-private-names.sh text <label>              text on stdin
#
# Exit status: 0 clean, 1 name found, 2 could not check.
# Commit author and committer addresses are deliberately not checked.
set -u
LC_ALL=C
export LC_ALL

# Case-insensitive. Written so that it does not match itself.
pattern='real[ _.-]*memory'

tmp=$(mktemp -d) || exit 2
trap 'rm -rf "$tmp"' EXIT
trap 'exit 2' HUP INT TERM
found=0

die() {
    echo "check-private-names: $*" >&2
    exit 2
}

# scan <label>: check $tmp/text, ignoring the GitHub account name, which is
# already public in this repository's URL.
scan() {
    sed -E 's,andrew-realmemory(/|[^A-Za-z0-9._-]|$),@\1,g' \
        "$tmp/text" > "$tmp/clean" || die "sed failed"
    grep -a -i -n -E -e "$pattern" "$tmp/clean" > "$tmp/hits"
    case $? in
        0)
            found=1
            echo "Company name found in $1:" >&2
            cut -c 1-200 "$tmp/hits" | sed 's/^/    /' >&2
            ;;
        1) ;;
        *) die "grep failed" ;;
    esac
}

mode=${1-}
[ $# -ge 2 ] || die "usage: $0 commits <rev-list args> | text <label>"
shift

case $mode in
    text)
        cat > "$tmp/text" || die "cannot read stdin"
        scan "$1"
        ;;
    commits)
        # Every commit is checked, not just the final state: a name added and
        # then removed is still public in the history.
        git rev-list "$@" > "$tmp/commits" || die "cannot list commits"
        while read -r commit; do
            short=$(git rev-parse --short "$commit") || die "bad commit $commit"

            git show -s --format=%B "$commit" > "$tmp/text" || die "git show failed"
            scan "$short, commit message"

            git show -m --format= --name-only --no-renames "$commit" \
                > "$tmp/text" || die "git show failed"
            scan "$short, file paths"

            git show -m --format= --unified=0 --no-renames --text --no-color \
                --no-ext-diff --no-textconv "$commit" > "$tmp/diff" ||
                die "git show failed"
            sed -n 's/^+//p' "$tmp/diff" > "$tmp/text" || die "sed failed"
            scan "$short, added lines"
        done < "$tmp/commits"
        ;;
    *) die "unknown mode: $mode" ;;
esac

exit "$found"
