#!/bin/sh
# Keyboard backlight controls for Karabiner.
#
#   up|down   change by one rung (instant, no fade)
#   off       jump straight to 0
#   max       jump straight to full
#
# Karabiner maps a tap to up/down and a hold to max/off, so holding a key
# lands on an end immediately instead of repeating.
set -eu

BIN="$HOME/.config/karabiner/kb-brightness"

# Keyboard backlight levels as KeyboardBrightnessClient values (0...1).
# 0.0094 is the dimmest point this Mac actually reaches (what the system
# reports with the slider at minimum); 1.0 is full. There is no extra rung
# between the dimmest point and 0.223: the jump out of the dim end is the
# biggest step, and the top of the ladder is unchanged. Off is separate, so a
# press from off lands on the first entry.
LEVELS="0.0094 0.2230 0.4000 0.6560 1.0000"

level() { "$BIN" get; }

step() {
    current=$(level)
    next=$(/usr/bin/awk -v c="$current" -v d="$1" -v levels="$LEVELS" 'BEGIN {
        n = split(levels, L, " ")
        cur = c + 0
        eps = 0.0005
        out = 0

        if (d == "up") {
            # Next level above the current value; stay at full.
            out = L[n]
            for (i = 1; i <= n; i++) {
                if (L[i] > cur + eps) { out = L[i]; break }
            }
        } else {
            # Largest level below the current value; nothing below the
            # dimmest means off.
            for (i = 1; i <= n; i++) {
                if (L[i] < cur - eps) out = L[i]
            }
        }

        printf "%.4f", out
    }')
    "$BIN" set "$next"
}

case "${1:-}" in
    up|down) step "$1" ;;
    off) "$BIN" set 0 ;;
    max) "$BIN" set 1 ;;
    *)
        echo "usage: kb-backlight.sh up|down|off|max" >&2
        exit 64
        ;;
esac
