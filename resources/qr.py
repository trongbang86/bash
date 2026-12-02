#!/usr/bin/env python3
# Usage:
# pbpaste | python3 qr.py # single QR
# pbpaste | python3 qr.py --split # split with ===N=== headers, one per Enter

import sys
import os
import math
import argparse

try:
    import qrcode
except ImportError:
    print("Error: qrcode not installed. Run: pip3 install qrcode", file=sys.stderr)
    sys.exit(1)

try:
    from PIL import Image
    HAS_PIL = True
except ImportError:
    HAS_PIL = False

QR_MAX_BYTES = 2953
CHUNK_SIZE = 2250  # stays under v40/ERROR_CORRECT_M byte-mode capacity (~2323B)


def make_qr(text):
    qr = qrcode.QRCode(error_correction=qrcode.constants.ERROR_CORRECT_M, border=2)
    qr.add_data(text)
    qr.make(fit=True)
    return qr


def terminal_cols():
    try:
        return os.get_terminal_size().columns
    except OSError:
        return 80


def fits_in_terminal(qr):
    width = qr.modules_count + 2 * qr.border
    return width <= terminal_cols()


def print_halfblock(qr):
    """Render QR using unicode half-blocks: 2 module rows → 1 terminal row."""
    border = qr.border
    mc = qr.modules_count
    total = mc + 2 * border

    def is_dark(r, c):
        rr, cc = r - border, c - border
        if 0 <= rr < mc and 0 <= cc < mc:
            return bool(qr.modules[rr][cc])
        return False

    for row in range(0, total, 2):
        line = []
        for col in range(total):
            t = is_dark(row, col)
            b = is_dark(row + 1, col) if row + 1 < total else False
            if t and b:
                line.append("\u2588")
            elif t and not b:
                line.append("\u2580")
            elif not t and b:
                line.append("\u2584")
            else:
                line.append(" ")
        print("".join(line))


def save_png(qr, path):
    img = qr.make_image(fill_color="black", back_color="white")
    img.save(path)


def osc8_link(path):
    """OSC 8 hyperlink — clickable in iTerm2 / most modern terminals."""
    uri = f"file://{path}"
    return f"\033]8;;{uri}\033\\{path}\033]8;;\033\\"


def display(qr, label, png_path):
    """Show QR in terminal if it fits, otherwise save PNG and print link."""
    print(f"\n {label}")
    if fits_in_terminal(qr):
        print()
        print_halfblock(qr)
    else:
        if HAS_PIL:
            save_png(qr, png_path)
            print(f" QR too wide for terminal ({qr.modules_count + 2*qr.border} cols needed).")
            print(f" Saved \u2192 {osc8_link(png_path)}")
        else:
            print(" QR too wide. Install pillow for PNG output: pip3 install pillow", file=sys.stderr)
            print_halfblock(qr)  # overflow, but best we can do


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--split", "-s", action="store_true")
    parser.add_argument("--chunk-size", "-c", type=int, default=CHUNK_SIZE)
    parser.add_argument("--text-only", "-t", action="store_true",
                        help="Print chunk payloads as plain text (no QR display). Used for testing.")
    args = parser.parse_args()

    data = sys.stdin.read().strip()
    if not data:
        print("Error: input is empty", file=sys.stderr)
        sys.exit(1)

    byte_len = len(data.encode("utf-8"))
    chunk_size = args.chunk_size

    if not args.split:
        if byte_len > QR_MAX_BYTES:
            total = math.ceil(byte_len / chunk_size)
            print(
                f"Input is {byte_len:,} bytes \u2014 QR max is {QR_MAX_BYTES:,} bytes.\n"
                f"Run with --split: needs {total} QR codes at {chunk_size} bytes/chunk.",
                file=sys.stderr,
            )
            sys.exit(1)
        qr = make_qr(data)
        display(qr, "QR", "/tmp/qr.png")
        return

    # Split mode — break only at line boundaries
    chunks = []
    current = []
    current_size = 0
    for line in data.splitlines(keepends=True):
        line_size = len(line.encode("utf-8"))
        if current_size + line_size > chunk_size and current:
            chunks.append("".join(current))
            current = [line]
            current_size = line_size
        else:
            current.append(line)
            current_size += line_size
    if current:
        chunks.append("".join(current))
    total = len(chunks)

    print(f"Input: {byte_len:,} bytes", file=sys.stderr)
    print(f"Chunk size: {chunk_size} bytes \u2192 {total} QR codes", file=sys.stderr)
    print(f"Headers: ===1=== \u2026 ==={total}===", file=sys.stderr)
    print(file=sys.stderr)

    if args.text_only:
        for i, chunk in enumerate(chunks, 1):
            sys.stdout.write(f"==={i}===\n{chunk}")
        return

    with open("/dev/tty") as tty:
        for i, chunk in enumerate(chunks, 1):
            sys.stdout.write(f" Press Enter for QR {i}/{total} \u2026 ")
            sys.stdout.flush()
            tty.readline()

            payload = f"==={i}===\n{chunk}"
            png_path = f"/tmp/qr_{i}_of_{total}.png"
            qr = make_qr(payload)
            display(qr, f"QR {i}/{total} ({len(chunk.encode())} bytes)", png_path)

    print(f"\nDone \u2014 {total} QR codes.")


if __name__ == "__main__":
    main()
