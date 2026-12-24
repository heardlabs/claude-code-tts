#!/usr/bin/env bash
# Hooks of the spoken-summary plugin (hooks/hooks.json runs this).
#   hook.sh prompt   UserPromptSubmit: ask Claude to end the reply with a <spoken> line
#   hook.sh stop     Stop: speak that line
# speak.sh and summary-mode.sh next to this file are copies of the ones in plugins/say
# (an installed plugin holds only its own folder); tests/plugin.test.sh checks they match.
#
# One voice only: install.sh, or the README's hand-written hook, may have put the same hooks in
# a settings file. This script looks there on every run. While such a Stop hook is there, that
# hook speaks and the plugin stays silent, whichever was installed first.
#
# Always exits 0 and prints no errors, so it can never block a prompt or fail a turn.
set -u
exec 2>/dev/null
input="$(cat)"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 0
command -v jq >/dev/null || exit 0
config="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
project="${CLAUDE_PROJECT_DIR:-$PWD}"

# jq: for each of our hooks on event $ev, the script path when it is written plainly, as
# install.sh ('/path/speak.sh') and the README (~/path/speak.sh) do, else "?".
# $re is a list of patterns the command must match, the same ones install.sh uses.
# shellcheck disable=SC2016
find_ours='.hooks[$ev][]?.hooks[]?.command? | strings
  | select(. as $c | all($re[]; . as $r | $c | test($r)))
  | (capture("bash (\u0027(?<q>/[^\u0027]*)\u0027|(?<h>~/[^ ]*))") | .q // .h) // "?"'

# installed <event> <patterns>: print the script an installed hook of ours runs. Fails if there
# is none, or if its script has been deleted.
installed() {
  local f path
  for f in "$config/settings.json" "$project/.claude/settings.json" "$project/.claude/settings.local.json"; do
    [ -f "$f" ] || continue
    # The ~ is text from the settings file, expanded by hand below.
    # shellcheck disable=SC2088
    while IFS= read -r path; do
      path="${path%$'\r'}"
      case "$path" in
        "?") echo "?"; return 0 ;;
        "~/"*) path="$HOME/${path#"~/"}" ;;
      esac
      [ -f "$path" ] && { echo "$path"; return 0; }
    done <<< "$(jq -r --arg ev "$1" --argjson re "$2" "$find_ours" "$f")"
  done
  return 1
}
speaker="$(installed Stop '["last_assistant_message", "say/speak\\.sh"]')"

case "${1:-}" in
  prompt)
    # No voice engine (the ones speak.sh knows): do not ask for a line nobody will hear.
    command -v say >/dev/null || command -v spd-say >/dev/null || command -v espeak-ng >/dev/null \
      || command -v espeak >/dev/null || command -v powershell.exe >/dev/null || exit 0
    # Summary mode of install.sh already asks for the line.
    installed UserPromptSubmit '["say/summary-mode\\.sh"]' >/dev/null && exit 0
    # An installed speak.sh from before summary mode would read the reply and then the line too.
    if [ -f "$speaker" ] && ! grep -q '<spoken>' "$speaker"; then exit 0; fi
    bash "$here/summary-mode.sh" </dev/null
    ;;
  stop)
    [ -z "$speaker" ] || exit 0
    text="$(printf '%s' "$input" | jq -r '.last_assistant_message | strings')"
    printf '%s' "$text" | bash "$here/speak.sh" >/dev/null
    ;;
esac
exit 0
