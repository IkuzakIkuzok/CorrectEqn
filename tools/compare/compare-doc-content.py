"""Lists content of an old Markdown document that is missing from a set of new documents.

Used when a document is split or moved (task 20261220-docs-split). Checks four kinds of content:
  sentences   every sentence of the old prose (split after ". " or "。") appears in the new prose,
              compared with whitespace collapsed;
  code spans  every backtick span appears in the new documents at least as often as in the old one;
  table rows  every table row appears with the same cells;
  code blocks every fenced code block appears verbatim.
Headings are not compared. Each missing item is printed; the exit code is 1 when anything is missing.

Usage:
  python tools/compare/compare-doc-content.py --old-rev <git revision> --old README.md \
      --new README.md docs/USAGE.md docs/LATEX-REFERENCE.md [--new-section docs/DEVELOPMENT.md "## Heading" ...]
"""

import argparse
import collections
import re
import subprocess
import sys

FENCE = re.compile(r"^```.*?^```[ \t]*$", re.MULTILINE | re.DOTALL)
SPAN = re.compile(r"`[^`\n]+`")


def read_rev(rev, path):
    data = subprocess.run(["git", "show", f"{rev}:{path}"], check=True, capture_output=True).stdout
    return data.decode("utf-8-sig").replace("\r\n", "\n")


def read_file(path):
    with open(path, encoding="utf-8-sig") as f:
        return f.read().replace("\r\n", "\n")


def section(text, heading):
    lines = text.split("\n")
    start = lines.index(heading)
    level = heading.split(" ")[0]
    end = next((i for i in range(start + 1, len(lines))
                if lines[i].startswith("#") and len(lines[i].split(" ")[0]) <= len(level)), len(lines))
    return "\n".join(lines[start:end])


def collapse(text):
    return re.sub(r"\s+", " ", text).strip()


def parts(text):
    blocks = FENCE.findall(text)
    rest = FENCE.sub("", text)
    rows, prose = [], []
    for line in rest.split("\n"):
        stripped = line.strip()
        if stripped.startswith("|"):
            rows.append(tuple(cell.strip() for cell in stripped.strip("|").split("|")))
        elif stripped.startswith("#"):
            prose.append("")
        else:
            prose.append(re.sub(r"^(- |\d+\. )", "", stripped))
    return blocks, rows, "\n".join(prose)


def sentences(prose):
    result = []
    for paragraph in re.split(r"\n\s*\n", prose):
        flat = collapse(paragraph)
        if flat:
            result += [s.strip() for s in re.split(r"(?<=\. )|(?<=。)", flat) if s.strip()]
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--old-rev", required=True)
    parser.add_argument("--old", required=True)
    parser.add_argument("--new", nargs="+", required=True)
    parser.add_argument("--new-section", nargs=2, action="append", default=[], metavar=("FILE", "HEADING"))
    args = parser.parse_args()

    old = read_rev(args.old_rev, args.old)
    new = [read_file(path) for path in args.new] + [section(read_file(f), h) for f, h in args.new_section]

    old_blocks, old_rows, old_prose = parts(old)
    new_parts = [parts(text) for text in new]
    new_blocks = [b for p in new_parts for b in p[0]]
    new_rows = {r for p in new_parts for r in p[1]}
    new_prose = collapse(" ".join(p[2] for p in new_parts))

    missing = []
    missing += ["sentence: " + s for s in sentences(old_prose) if s not in new_prose]
    old_spans = collections.Counter(SPAN.findall(old))
    new_spans = collections.Counter(SPAN.findall("\n".join(new)))
    missing += [f"code span: {span} (old {count}, new {new_spans[span]})"
                for span, count in old_spans.items() if new_spans[span] < count]
    missing += ["table row: | " + " | ".join(row) + " |" for row in old_rows if row not in new_rows]
    missing += ["code block:\n" + block for block in old_blocks if block not in new_blocks]

    for item in missing:
        print(item)
    print(f"{args.old}: {len(missing)} missing", file=sys.stderr)
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
