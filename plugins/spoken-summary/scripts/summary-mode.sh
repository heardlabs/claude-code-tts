#!/usr/bin/env bash
# Summary mode for the read-aloud Stop hook (opt-in: bash install.sh --summary).
# Claude Code runs this as a UserPromptSubmit hook and adds what it prints to Claude's
# context for that turn (https://code.claude.com/docs/en/hooks). It asks Claude to end its
# reply with one <spoken> line; speak.sh then reads only that line instead of the reply.
# No API key and no extra model call: the summary is written by the same Claude turn.
cat >/dev/null 2>&1 || true
cat <<'TXT'
Spoken summary mode is on (claude-code-tts by Heard). End every reply with one final line of the form <spoken>...</spoken>. Inside it, write a short spoken briefing of this reply, at most 35 words: which task, how it went, and who moves next (if the user must decide or act, say exactly what). Plain spoken sentences only: no code, file paths, URLs, markdown or emoji. Only this line is read aloud, so do not repeat it elsewhere.
TXT
