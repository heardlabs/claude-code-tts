#!/usr/bin/env bash
# Speak text with the computer's built-in voice, in the background, and return at once.
# Several calls at once (parallel agent sessions) queue up and speak one after another.
#   speak.sh "text"        or        echo "text" | speak.sh
# macOS: say. Linux: spd-say, espeak-ng or espeak. Windows / WSL: PowerShell System.Speech.
# Optional: SAY_VOICE (voice name), SAY_RATE (words per minute).
set -u

if [ $# -gt 0 ]; then text="$*"; else text="$(cat)"; fi
# A reply that holds a <spoken>...</spoken> block (summary mode, see summary-mode.sh) is
# spoken as that block only: the last one, if there are several.
if [[ "$text" == *"<spoken>"*"</spoken>"* ]]; then
  block="${text##*<spoken>}"; block="${block%%</spoken>*}"
  [ -n "${block//[[:space:]]/}" ] && text="$block"
fi
text="${text//<spoken>/}"; text="${text//<\/spoken>/}"
# Strip markdown marks and newlines, cap the length so a long reply is not read for minutes.
text="$(printf '%s' "$text" | tr -d '`*_#>' | tr '\n\r\t' '   ' | cut -c1-600)"
[ -n "${text// /}" ] || { echo "speak.sh: nothing to say" >&2; exit 1; }

voice="${SAY_VOICE:-}"
rate="${SAY_RATE:-}"

# Text always goes in on stdin, so text starting with "-" is never read as an option.
speak() {
if command -v say >/dev/null 2>&1; then
  args=(-f -)
  [ -n "$voice" ] && args+=(-v "$voice")
  [ -n "$rate" ] && args+=(-r "$rate")
  printf '%s' "$text" | say "${args[@]}"
elif command -v spd-say >/dev/null 2>&1; then
  args=(-e)
  [ -n "$voice" ] && args+=(-y "$voice")
  printf '%s' "$text" | spd-say -w "${args[@]}"
elif command -v espeak-ng >/dev/null 2>&1 || command -v espeak >/dev/null 2>&1; then
  bin="$(command -v espeak-ng || command -v espeak)"
  args=(--stdin)
  [ -n "$voice" ] && args+=(-v "$voice")
  [ -n "$rate" ] && args+=(-s "$rate")
  printf '%s' "$text" | "$bin" "${args[@]}"
elif command -v powershell.exe >/dev/null 2>&1; then
  printf '%s' "$text" | powershell.exe -NoProfile -Command \
    'Add-Type -AssemblyName System.Speech; (New-Object System.Speech.Synthesis.SpeechSynthesizer).Speak([Console]::In.ReadToEnd())'
fi
}

if ! command -v say >/dev/null 2>&1 && ! command -v spd-say >/dev/null 2>&1 && ! command -v espeak-ng >/dev/null 2>&1 \
   && ! command -v espeak >/dev/null 2>&1 && ! command -v powershell.exe >/dev/null 2>&1; then
  echo "speak.sh: no text-to-speech engine found. On Linux install espeak-ng or speech-dispatcher." >&2
  exit 2
fi

# One voice at a time: updates from parallel sessions wait their turn instead of
# talking over each other. The lock is a file created with bash's noclobber, which is
# O_EXCL in the shell itself: `mkdir` is not exclusive under uutils coreutils (0.10.0 on
# GitHub's ubuntu-latest), where several callers can all "succeed" at once. A lock older than
# 2 minutes is treated as stale.
lock="${TMPDIR:-/tmp}/claude-say.lockfile"
(
  until ( set -C; : > "$lock" ) 2>/dev/null; do
    if [ -n "$(find "$lock" -maxdepth 0 -mmin +2 2>/dev/null)" ]; then rm -f "$lock"; fi
    sleep 0.3
  done
  trap 'rm -f "$lock"' EXIT
  speak
) >/dev/null 2>&1 &

echo "speaking: $text"
