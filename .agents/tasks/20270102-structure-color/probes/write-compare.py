# Compares two outputs of write-all.ps1 (main, candidate): prints the number of cases, how many written texts differ,
# how many cases the candidate newly refuses or newly writes, and each differing case as mode, input, main, candidate.
import sys
def load(path):
    rows = {}
    for line in open(path, encoding='utf-8-sig').read().splitlines():
        mode, source, text = line.split('\t', 2)
        rows[(mode, source)] = text
    return rows
main, candidate = load(sys.argv[1]), load(sys.argv[2])
differ = [k for k in main if main[k] != candidate.get(k)]
refused = [k for k in differ if candidate[k].startswith('WRITE FAIL')]
written = [k for k in differ if main[k].startswith('WRITE FAIL')]
print(f'{len(main)} cases, {len(differ)} differ, {len(refused)} newly refused, {len(written)} newly written')
for k in differ: print(f'{k[0]}\t{k[1]}\n  main:      {main[k]}\n  candidate: {candidate[k]}')
