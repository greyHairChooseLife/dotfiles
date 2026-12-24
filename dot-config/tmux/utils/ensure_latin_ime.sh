#!/usr/bin/env bash
# Force the kime input category to Latin.
#
# Why this exists: kime stores one global category in kime-indicator.sock.
# The indicator server sends the current 1-byte category to every client on
# connect (1 = Hangul, 0 = Latin) and adopts a byte written back by the client.
# Every kime frontend publishes its state through that same write, and every
# engine re-reads the shared state before handling a key, so writing 0 switches
# kime to Latin for the next keypress in any client.
#
# This replaces feeding kime a synthetic Hangul hotkey with xdotool: kime
# matches hotkeys on the exact modifier state, so a synthetic key sent while
# Ctrl/Alt/Shift were still held from a tmux chord was ignored. Writing the
# socket byte does not depend on modifiers or on which X window has focus.
#
# The read is only meaningful with `global_category_state: true` in
# ~/.config/kime/config.yaml. It exits silently when kime or nc is missing.

set -u

sock="${XDG_RUNTIME_DIR:-/tmp}/kime-indicator.sock"

[ -S "$sock" ] || exit 0
command -v nc >/dev/null 2>&1 || exit 0

read_category() {
    nc -U -w1 "$sock" 2>/dev/null | od -An -tu1 | tr -d ' \n'
}

# Already Latin: nothing to publish. Racing tmux bindings only write the same
# byte, so no lock is needed.
[ "$(read_category)" = "1" ] || exit 0

printf '\000' | nc -U -w1 "$sock" >/dev/null 2>&1 || exit 0
