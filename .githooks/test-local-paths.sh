#!/bin/sh
# Self-test for check-local-paths.sh. Runs in a throwaway repository.
# Usage: sh .githooks/test-local-paths.sh

src=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp" || exit 1
git init -q
git config user.email test@example.com
git config user.name test
mkdir .githooks
cp "$src/check-local-paths.sh" "$src/pre-commit" .githooks/
git config core.hooksPath .githooks

export HOME=/home/te.st+user
fail=0
report() { # report <expected> <got> <description>
    if [ "$1" = "$2" ]; then echo "ok    $3"; else echo "FAIL  $3 (expected $1, got $2)"; fail=1; fi
}

# Content check through a real commit (pre-commit hook).
commit() { # commit <block|pass> <description> <content>
    printf '%s\n' "$3" > f.txt
    git add f.txt
    if git commit -q -m test >/dev/null 2>&1; then got=pass; else got=block; fi
    report "$1" "$got" "$2"
    git rm -q --cached f.txt >/dev/null 2>&1; rm -f f.txt
}

# Message check by calling the checker directly (as commit-msg does).
message() { # message <block|pass> <description> <message text>
    printf '%s\n' "$3" > msg.txt
    if sh .githooks/check-local-paths.sh msg.txt >/dev/null 2>&1; then got=pass; else got=block; fi
    report "$1" "$got" "$2"
    rm -f msg.txt
}

commit block "Windows home path"          'C:\Users\te.st+user\src\a.cs'
commit block "Drive path outside home"    'see C:/work/data.bin'
commit block "JSON-escaped path"          '"p": "C:\\Users\\te.st+user\\x"'
commit block "Git Bash home path"         'at /c/Users/te.st+user/src'
commit block "Unix home path"             'at /home/te.st+user/src'
commit block "UNC path"                   'at \\server\share\data'
commit block "JSON-escaped UNC path"      '"p": "\\\\server\\share"'
commit pass  "URL"                        'see https://github.com/x/y'
commit pass  "Relative path"              'Mira.Core/Foo.cs'
commit pass  "Similar user name"          '/home/te.st+userX'
commit pass  "Regex-special name as text" '/home/teXst+user'
commit pass  "C# regex escapes"           'new Regex("\\d+\\.\\w+|\\bword\\b")'
commit pass  "LaTeX line break + command"  'a & b \\\hline\end{tabular}'
commit pass  "JSON LaTeX break + command" '"\\notag\\end{gather}"'
commit pass  "LaTeX break, space, command" 'a \\ \midrule'
commit block "UNC path after text"        'at \\nas01\share'

message block "Path in commit message"    'Moved files from C:\work'
message pass  "Clean commit message"      'Refactor plot settings'
message block "Path in a '#' line"         "$(printf 'Update\n# C:\\work\\path')"
message pass  "Path below scissors line"  "$(printf 'Update\n# ------------------------ >8 ------------------------\n+ C:\\work\\x')"
if sh .githooks/check-local-paths.sh does-not-exist.txt >/dev/null 2>&1; then got=pass; else got=block; fi
report block "$got" "Missing message file"

printf '%s\n' 'C:\fixture dir\' > .githooks/local-path-allowlist
git add .githooks/local-path-allowlist
commit pass  "Allowlisted string"         'path C:\fixture dir\a.bin'
commit block "Other path in same line"    'C:\fixture dir\a.bin and C:\Users\te.st+user\x'
printf '%s\n' 'allowed' > .githooks/local-path-allowlist
git add .githooks/local-path-allowlist
commit block "Allowlist entry inside its own marker (no loop)" 'C:/allowed'
: > .githooks/local-path-allowlist
git add .githooks/local-path-allowlist
commit block "Empty allowlist"            'C:\Users\te.st+user\x'
printf '# comment only\n' > .githooks/local-path-allowlist
git add .githooks/local-path-allowlist
commit block "Comment-only allowlist"     'C:\Users\te.st+user\x'
git rm -q --cached .githooks/local-path-allowlist; rm .githooks/local-path-allowlist

# The check must fail closed when git grep itself fails.
mkdir stub
printf '#!/bin/sh\nexit 128\n' > stub/git
chmod +x stub/git
if PATH="$tmp/stub:$PATH" sh .githooks/check-local-paths.sh --index >/dev/null 2>&1; then got=pass; else got=block; fi
report block "$got" "git grep failure"

[ "$fail" = 0 ] && echo "All tests passed." || echo "Some tests FAILED."
exit "$fail"
