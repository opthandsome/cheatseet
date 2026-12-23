#!/usr/bin/env bash
# b64_recv.sh - receive a file pasted as base64 chunks (Windows -> Guacamole clipboard -> Kali)
#
# Usage:
#   ./b64_recv.sh -o <out_file> [-s <sha256>]          paste each chunk, then type 'done'
#   ./b64_recv.sh -f <saved.b64> -o <out_file> [-s ..] decode an already-saved base64 file
#   ./b64_recv.sh -o <out_file> -s <sha256> ...        verify SHA256 after decoding
#
# Typing 'abort' cancels. Blank lines and whitespace are ignored.

set -u

OUT=""
SHA=""
SRC=""

usage() {
    sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
}

while getopts "o:s:f:h" opt; do
    case "$opt" in
        o) OUT="$OPTARG" ;;
        s) SHA="$(printf '%s' "$OPTARG" | tr 'A-F' 'a-f')" ;;
        f) SRC="$OPTARG" ;;
        *) usage ;;
    esac
done

[ -n "$OUT" ] || usage

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

if [ -n "$SRC" ]; then
    if [ ! -r "$SRC" ]; then
        echo "[-] cannot read $SRC"
        exit 1
    fi
    INPUT="$SRC"
    MODE_FILE=1
else
    INPUT="/dev/stdin"
    MODE_FILE=0
    echo "[*] Paste each base64 chunk and press Enter. Type 'done' when finished, 'abort' to cancel."
fi

total=0
while IFS= read -r line; do
    if [ "$MODE_FILE" -eq 0 ]; then
        if [ "$line" = "done" ]; then
            break
        fi
        if [ "$line" = "abort" ]; then
            echo "[!] aborted"
            exit 1
        fi
    fi
    line="${line//[[:space:]]/}"
    if [ -z "$line" ]; then
        continue
    fi
    if [[ ! "$line" =~ ^[A-Za-z0-9+/=]+$ ]]; then
        echo "[-] line has non-base64 characters, skipped"
        continue
    fi
    printf '%s' "$line" >> "$TMP"
    total=$((total + ${#line}))
    if [ "$MODE_FILE" -eq 0 ]; then
        echo "    received $total base64 chars so far"
    fi
done < "$INPUT"

if [ ! -s "$TMP" ]; then
    echo "[-] no data received"
    exit 1
fi

if ! tr -d '\n' < "$TMP" | base64 -d -i > "$OUT" 2>/dev/null; then
    echo "[-] base64 decode failed (chunk missing or pasted incorrectly). Delete $OUT and paste again."
    exit 1
fi

got="$(sha256sum "$OUT" | cut -d' ' -f1)"
echo "[+] wrote $OUT ($(stat -c %s "$OUT") bytes)"
echo "[+] sha256 $got"
command -v file >/dev/null 2>&1 && file "$OUT"

if [ -n "$SHA" ]; then
    if [ "$got" = "$SHA" ]; then
        echo "[+] SHA256 MATCH"
    else
        echo "[-] SHA256 MISMATCH (expected $SHA). Paste the chunks again."
        exit 2
    fi
fi
