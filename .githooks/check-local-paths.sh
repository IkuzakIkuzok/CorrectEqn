#!/bin/sh
# Detect absolute local paths. Any failure of the check itself is treated as a rejection.
#   check-local-paths.sh --index   check every tracked file in the index (pre-commit)
#   check-local-paths.sh <file>    check a commit message file (commit-msg); everything below the
#                                  scissors line of `git commit -v` is ignored. Lines starting with '#'
#                                  are checked too, since Git does not always strip them.
#
# Allowed strings: .githooks/local-path-allowlist, one fixed string per line ('#' for comments).
# Allowed strings are blanked out; any other path on the same line is still reported.
# An entry must cover the whole path: allowing only 'fixture' still reports the 'C:/' in 'C:/fixture'.
# Exit: 0 = clean, 1 = paths found or the check could not be completed.

allowlist=".githooks/local-path-allowlist"

abort() {
    echo "error: local path check could not be completed ($1). Commit aborted." >&2
    exit 1
}

tmp=$(mktemp -d) || abort "mktemp failed"
trap 'rm -rf "$tmp"' EXIT

user=$(basename "$HOME") || abort "cannot determine user name"
[ -n "$user" ] || abort "empty user name"
user_re=$(printf '%s' "$user" | sed 's/[][\.*^$+?(){}|/]/\\&/g') || abort "cannot escape user name"

# 1. Drive-letter paths:   C:\..., C:/..., C:\\... (JSON)
# 2. This user's home:     C:\Users\<user>, /c/Users/<user>, /home/<user>, /Users/<user>
# 3. UNC paths:            \\server\share, \\\\server\\share (JSON); server and share need 2+ chars
pattern='(^|[^A-Za-z])[A-Za-z]:[\/]'
pattern="$pattern"'|(Users|home)[\/]+'"$user_re"'([^A-Za-z0-9_.-]|$)'
pattern="$pattern"'|(^|[^\])\\\\[A-Za-z0-9][A-Za-z0-9_.-]+\\[A-Za-z0-9$][A-Za-z0-9_.$-]+'
pattern="$pattern"'|(^|[^\])\\\\\\\\[A-Za-z0-9][A-Za-z0-9_.-]+\\\\[A-Za-z0-9$][A-Za-z0-9_.$-]+'

# Step 1: collect candidate lines into $tmp/matches.
if [ "${1:-}" = "--index" ]; then
    git grep --cached -n -I -i -E -e "$pattern" -- . ':(exclude).githooks/' > "$tmp/matches"
    status=$?
else
    msg=${1:-}
    [ -n "$msg" ] || abort "no message file given"
    [ -f "$msg" ] && [ -r "$msg" ] || abort "cannot read message file: $msg"
    sed -e '/^# -\{24\} >8 -\{24\}$/,$d' "$msg" > "$tmp/body" || abort "cannot strip the diff below the scissors line"
    grep -n -i -E -e "$pattern" "$tmp/body" > "$tmp/matches"
    status=$?
fi
[ "$status" -le 1 ] || abort "search failed with exit $status"
[ -s "$tmp/matches" ] || exit 0

# Step 2: blank out allowed strings, then search again.
if [ -e "$allowlist" ]; then
    [ -f "$allowlist" ] && [ -r "$allowlist" ] || abort "cannot read $allowlist"
    awk -v list="$allowlist" '
        BEGIN {
            while ((r = (getline line < list)) > 0)
                if (line != "" && line !~ /^#/) a[++n] = line
            if (r < 0) exit 2
        }
        { s = $0
          for (i = 1; i <= n; i++) {
              # Replace left to right without re-scanning the replaced part.
              out = ""; rest = s
              while ((k = index(rest, a[i])) > 0) {
                  out = out substr(rest, 1, k - 1) "<allowed>"
                  rest = substr(rest, k + length(a[i]))
              }
              s = out rest
          }
          print s }' "$tmp/matches" > "$tmp/blanked" || abort "allowlist processing failed"
    grep -i -E -e "$pattern" "$tmp/blanked" > "$tmp/matches"
    status=$?
    [ "$status" -le 1 ] || abort "search failed with exit $status"
    [ -s "$tmp/matches" ] || exit 0
fi

echo "error: absolute local paths found." >&2
echo "Replace them with repository-relative paths or placeholders such as <repo>." >&2
cat "$tmp/matches" >&2
exit 1
