#!/usr/bin/env python3
# Reassembles chunks produced by qr.py --split
#
# Each chunk scanned from a QR code looks like:
# ===1===
# <data>
#
# Usage:
# cat chunks.txt | python3 qr_join.py # stdout
# cat chunks.txt | python3 qr_join.py | pbcopy # to clipboard

import sys
import re


def main():
    text = sys.stdin.read()

    # Split on ===N=== lines, capturing the number
    parts = re.split(r'===(\d+)===\n?', text)
    # parts = [ignored_prefix, '1', chunk1, '2', chunk2, ...]

    if len(parts) < 3:
        print("Error: no ===N=== markers found in input.", file=sys.stderr)
        sys.exit(1)

    # Pair up (number, chunk) — skip parts[0] (text before first header)
    pairs = []
    it = iter(parts[1:])
    for num, chunk in zip(it, it):
        pairs.append((int(num), chunk))

    if not pairs:
        print("Error: could not parse any chunks.", file=sys.stderr)
        sys.exit(1)

    pairs.sort(key=lambda x: x[0])

    total = pairs[-1][0]
    found = [n for n, _ in pairs]
    missing = [i for i in range(1, total + 1) if i not in found]
    if missing:
        print(f"Warning: missing chunks {missing} — output will be incomplete.", file=sys.stderr)

    print(f"Reassembled {len(pairs)}/{total} chunks.", file=sys.stderr)

    result = "".join(chunk for _, chunk in pairs)
    sys.stdout.write(result)


if __name__ == "__main__":
    main()
