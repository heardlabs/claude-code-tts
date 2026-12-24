#!/usr/bin/env bash
# Tests for the spoken-summary plugin: hook registration, what it speaks, that it never fails a
# turn, and that it and an install.sh hook never both speak. Uses fake voice engines.
#   bash tests/plugin.test.sh
# Variables such as rc are read inside the quoted conditions that check() evals.
# shellcheck disable=SC2034,SC2016
set -u
here="$(cd "$(dirname "$0")" && pwd)"
root="$here/.."
plugin="$root/plugins/spoken-summary"
say="$root/plugins/say/skills/say"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "  ok   $1"; }
bad() { fail=$((fail+1)); echo "  FAIL $1"; [ -n "${2:-}" ] && echo "       $2"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "${3:-}"; fi; }

cfg="$work/claude config"   # a space, to check quoting
s="$cfg/settings.json"
proj="$work/project"
said="$work/said"
mkdir -p "$work/home" "$work/bin" "$work/tmp" "$cfg" "$proj/.claude"
# Fake engines for every platform, so no real voice is used. One line in $said per spoken text.
for e in say spd-say espeak-ng espeak powershell.exe; do
  printf '#!/bin/sh\nprintf "%%s\\n" "$(cat)" >> "$SAY_LOG"\n' > "$work/bin/$e"; chmod +x "$work/bin/$e"
done

inst() { HOME="$work/home" CLAUDE_CONFIG_DIR="$cfg" bash "$root/install.sh" "$@" >"$work/out" 2>&1; }
# run_cmd <command>: run a hook command the way Claude Code does, stdin passed through.
run_cmd() {
  (cd "$proj" && HOME="$work/home" CLAUDE_CONFIG_DIR="$cfg" CLAUDE_PROJECT_DIR="$proj" CLAUDE_PLUGIN_ROOT="$plugin" \
    TMPDIR="$work/tmp" SAY_LOG="$said" PATH="${TEST_PATH:-$work/bin:$PATH}" "${BASH:-bash}" -c "$1")
}
cmds() { jq -r ".hooks.$2[]?.hooks[]?.command" "$1" 2>/dev/null | tr -d '\r'; }
# fire <event> <json>: run every registered command for the event, settings file and plugin.
fire() {
  local c
  { cmds "$s" "$1"; cmds "$proj/.claude/settings.local.json" "$1"; cmds "$plugin/hooks/hooks.json" "$1"; } > "$work/cmds"
  while IFS= read -r c; do printf '%s' "$2" | run_cmd "$c"; done < "$work/cmds"
}
# Wait for the background voices, then leave time for a second one to show up.
settle() { for _ in $(seq 1 30); do [ -s "$said" ] && break; sleep 0.1; done; sleep 1; }
turn() { rm -f "$said"; fire Stop "$1"; settle; }
voices() { if [ -f "$said" ]; then grep -c '' "$said"; else echo 0; fi; }
asks() { fire UserPromptSubmit '{"prompt":"hi"}' | grep -c 'Spoken summary mode is on'; }
reply='{"hook_event_name":"Stop","session_id":"s1","last_assistant_message":"Long reply with `code`.\n\n<spoken>Login fix is in, tests pass. Your call.</spoken>"}'
line='Login fix is in, tests pass. Your call.'
one_summary='[ "$(voices)" = 1 ] && [ "$(cat "$said")" = "$line" ]'
seen() { cat "$said" 2>/dev/null; }
reset() { rm -rf "$cfg" "$proj/.claude"; mkdir -p "$cfg" "$proj/.claude"; }

echo "spoken-summary plugin"

# 1. what the plugin registers
h="$plugin/hooks/hooks.json"
check "registers one UserPromptSubmit and one Stop hook, nothing else" \
  '[ "$(jq -c "[.hooks | to_entries[] | .key, (.value | length), (.value[0].hooks | length)]" "$h" | tr -d "\r")" = "[\"UserPromptSubmit\",1,1,\"Stop\",1,1]" ]'
check "the Stop hook is async, the UserPromptSubmit hook is not" \
  'jq -e ".hooks.Stop[0].hooks[0].async == true and (.hooks.UserPromptSubmit[0].hooks[0] | has(\"async\") | not)" "$h" >/dev/null'
check "the marketplace lists both plugins, and the names match their manifests" \
  'jq -e "[.plugins[] | {name, source}] == [{name: \"say\", source: \"./plugins/say\"}, {name: \"spoken-summary\", source: \"./plugins/spoken-summary\"}]" "$root/.claude-plugin/marketplace.json" >/dev/null && jq -e ".name == \"spoken-summary\"" "$plugin/.claude-plugin/plugin.json" >/dev/null'
check "the say plugin still has no hooks" \
  '[ ! -e "$root/plugins/say/hooks" ] && jq -e "has(\"hooks\") | not" "$root/plugins/say/.claude-plugin/plugin.json" >/dev/null'
check "speak.sh and summary-mode.sh are the same as in the say plugin" \
  'cmp -s "$plugin/scripts/speak.sh" "$say/speak.sh" && cmp -s "$plugin/scripts/summary-mode.sh" "$say/summary-mode.sh"'
check "the scripts keep LF line endings on Windows checkouts" \
  '[ "$(cd "$root" && git check-attr eol plugins/spoken-summary/scripts/hook.sh)" = "plugins/spoken-summary/scripts/hook.sh: eol: lf" ]'

# 2. the plugin alone
check "plugin alone: asks for the <spoken> line once" '[ "$(asks)" = 1 ]'
turn "$reply"; check "plugin alone: speaks only the summary, once" "$one_summary" "$(seen)"
turn '{"last_assistant_message":"Short reply."}'
check "a reply without a <spoken> line is read as in summary mode" '[ "$(seen)" = "Short reply." ]' "$(seen)"
echo '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"true"}]}]}}' > "$s"
turn "$reply"; check "an unrelated Stop hook does not silence the plugin" "$one_summary" "$(seen)"
printf '{"a": 1,' > "$s"
turn "$reply"; check "an invalid settings.json does not silence the plugin" "$one_summary" "$(seen)"

# 3. together with install.sh: exactly one voice, one request. fire() runs the installed hook
#    before the plugin's; the parallel check runs them at the same time, as Claude Code does.
reset; inst
check "raw reading + plugin: asks for the line once" '[ "$(asks)" = 1 ]'
turn "$reply"; check "raw reading + plugin: one voice, and it speaks the summary" "$one_summary" "$(seen)"
rm -f "$said"
for i in 1 2 3 4; do
  for f in "$s" "$h"; do printf '%s' "$reply" | run_cmd "$(cmds "$f" Stop)" & done
done; wait
for _ in $(seq 1 60); do [ "$(voices)" -ge 4 ] && break; sleep 0.1; done; sleep 1
check "raw reading + plugin: 4 turns with both hooks in parallel give 4 voices" '[ "$(voices)" = 4 ]' "$(seen)"
turn '{"last_assistant_message":"Short reply."}'
check "raw reading + plugin: one voice for a reply without the line" '[ "$(seen)" = "Short reply." ]' "$(seen)"

inst --summary
check "install.sh --summary + plugin: asks for the line once" '[ "$(asks)" = 1 ]'
turn "$reply"; check "install.sh --summary + plugin: one voice" "$one_summary" "$(seen)"

inst --uninstall
check "after install.sh --uninstall the plugin asks again" '[ "$(asks)" = 1 ]'
turn "$reply"; check "after install.sh --uninstall the plugin speaks again" "$one_summary" "$(seen)"

# An install from before summary mode: its speak.sh does not know the <spoken> line.
inst
cat > "$cfg/skills/say/speak.sh" <<'F'
#!/usr/bin/env bash
cat | tr '\n' ' ' | say
F
check "older raw reading install + plugin: does not ask for the line" '[ "$(asks)" = 0 ]'
turn '{"last_assistant_message":"Raw reply."}'
check "older raw reading install + plugin: one voice" '[ "$(voices)" = 1 ]' "$(seen)"

rm -rf "$cfg/skills"
turn "$reply"; check "installed hook whose speak.sh was deleted: the plugin speaks" "$one_summary" "$(seen)"

# Hooks written by hand, in the README's form and in other forms, in user and project settings.
hand() { jq -n --arg c "$1" '{hooks: {Stop: [{hooks: [{type: "command", command: $c, async: true}]}]}}'; }
mkdir -p "$work/home/.claude/skills"; cp -r "$say" "$work/home/.claude/skills/"
chmod +x "$work/home/.claude/skills/say/speak.sh"
reset; hand "jq -r '.last_assistant_message // empty' | bash ~/.claude/skills/say/speak.sh >/dev/null" > "$s"
turn "$reply"; check "README's hand-written hook + plugin: one voice" "$one_summary" "$(seen)"
reset; hand "jq -r '.last_assistant_message // empty' | \"\$HOME\"/.claude/skills/say/speak.sh >/dev/null" > "$s"
turn "$reply"; check "hand-written hook in another form + plugin: one voice" "$one_summary" "$(seen)"
reset; hand "jq -r '.last_assistant_message // empty' | bash ~/.claude/skills/say/speak.sh >/dev/null" > "$proj/.claude/settings.local.json"
turn "$reply"; check "hand-written hook in project settings + plugin: one voice" "$one_summary" "$(seen)"
reset

# 4. nothing it meets may block a prompt or fail a turn: exit 0, no output
quiet() { # quiet <name> <mode> <stdin>
  rm -f "$said"
  printf '%s' "$3" | run_cmd "bash \"\$CLAUDE_PLUGIN_ROOT/scripts/hook.sh\" $2" >"$work/out" 2>"$work/err"; rc=$?
  sleep 0.5
  check "$1: exit 0, no output, no voice" '[ $rc -eq 0 ] && [ ! -s "$work/out" ] && [ ! -s "$work/err" ] && [ ! -s "$said" ]' "rc $rc: $(cat "$work/out" "$work/err")$(seen)"
}
quiet "malformed stdin" stop '{"last_assistant_message": "x'
quiet "empty stdin" stop ''
quiet "no last_assistant_message" stop '{"session_id":"s1"}'
quiet "last_assistant_message is not text" stop '{"last_assistant_message":{"a":1}}'
quiet "empty reply" stop '{"last_assistant_message":""}'
printf '{"prompt": "x' | run_cmd "$(cmds "$h" UserPromptSubmit)" >"$work/out" 2>&1; rc=$?
check "malformed stdin on UserPromptSubmit: exit 0" '[ $rc -eq 0 ]' "$(cat "$work/out")"

# PATHs with only the named tools. On Windows copies of the tools would miss their DLLs.
case "$(uname -s)" in
  MINGW*|MSYS*) echo "  skip missing jq and missing engine checks (Windows)" ;;
  *)
    for d in nojq noengine; do
      mkdir -p "$work/$d"
      for t in bash sh cat dirname tr cut grep find rm sleep; do ln -sf "$(command -v "$t")" "$work/$d/$t"; done
    done
    ln -sf "$work/bin/say" "$work/nojq/say"; ln -sf "$(command -v jq)" "$work/noengine/jq"
    TEST_PATH="$work/nojq" quiet "no jq, Stop" stop "$reply"
    TEST_PATH="$work/nojq" quiet "no jq, UserPromptSubmit" prompt '{"prompt":"hi"}'
    TEST_PATH="$work/noengine" quiet "no voice engine, Stop" stop "$reply"
    TEST_PATH="$work/noengine" quiet "no voice engine, UserPromptSubmit" prompt '{"prompt":"hi"}'
    ;;
esac

# 5. no reply text left on disk by any run above
rm -f "$said" "$work/out" "$work/err"; sleep 0.5
check "leaves no reply text and no lock in the temp folder" '[ -z "$(ls -A "$work/tmp")" ]' "$(ls -A "$work/tmp")"

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
