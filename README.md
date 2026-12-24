# Heard claude-code-tts: text-to-speech for Claude Code and Codex that speaks a short summary, not every word

Free read-aloud hook for Claude Code by Heard (heard.dev), the makers of [Parrot by Heard](https://heard.dev/?utm_source=github&utm_medium=organic&utm_campaign=say-skill). It works with Codex too. The `/say` skill speaks a short spoken summary of Claude Code's reply instead of reading everything. Can you use text-to-speech with Claude Code? Yes. This open-source (MIT) repo uses your computer's built-in voice, with no API key and no account. Want the reply itself read out? An optional `Stop` hook reads each response aloud when a task completes (markdown stripped, first 600 characters), or, with the `spoken-summary` plugin or in summary mode (`--summary`), only a one-line spoken summary that Claude writes at the end of every reply.

## Hear a one-line summary of every reply (Claude Code plugin)

Two commands install the `spoken-summary` plugin. Claude then ends every reply with a one-line summary, and your computer's built-in voice speaks that line (needs `jq`):

```bash
claude plugin marketplace add heardlabs/claude-code-tts
claude plugin install spoken-summary@heard-say
```

Start a new Claude Code session, or type `/reload-plugins` in an open one. To remove it:

```bash
claude plugin uninstall spoken-summary@heard-say
```

- **How it works:** the plugin adds the same two hooks as [summary mode](#summary-mode-a-short-spoken-summary-of-every-reply-automatically): a `UserPromptSubmit` hook that asks Claude for the line, and a `Stop` hook that speaks it. The line also appears on screen, as `<spoken>...</spoken>`. If a reply has no such line, the start of the reply is read (first 600 characters).
- **With the installer below as well:** only one of them speaks. While the installer's `Stop` hook is in your user or project settings, that hook speaks and the plugin's stays silent, whichever you installed first. If you ran the installer before it had `--summary`, run it again, or it keeps reading the raw reply.
- **In a one-shot `claude -p` run** you may hear nothing, because Claude Code can exit before the background hook starts the voice.
- **Without `jq` or a voice engine** the plugin does nothing and shows no error.
- **Systems:** the plugin uses the same speech script as the installer ([supported systems](#supported-systems)). Its hooks are tested on Linux with stand-in voice engines, not yet on macOS or Windows. They are Bash scripts, so on Windows Claude Code needs Git Bash or WSL.
- **Claude Code only.** It does not include `/say`, which is the separate `say` plugin ([install](#install)).

## Make Claude Code read its responses out loud (Stop hook)

One command installs the `/say` skill and a `Stop` hook that reads each Claude Code reply aloud (needs `jq`):

```bash
curl -fsSL https://raw.githubusercontent.com/heardlabs/claude-code-tts/main/install.sh | bash
```

It copies the skill to `~/.claude/skills/say`, merges the hook into `~/.claude/settings.json` with `jq`, keeps your other hooks and backs the file up first. Running it again updates the install without adding a second voice. Add `--summary` for [summary mode](#summary-mode-a-short-spoken-summary-of-every-reply-automatically), `--with-codex` to also install `$say` for Codex, `--no-hook` for the skill alone, or `--uninstall` to remove only what it added. From a clone: `bash claude-code-tts/install.sh`.

**By hand,** if you prefer to edit the file yourself, first get the speech script:

```bash
git clone https://github.com/heardlabs/claude-code-tts
mkdir -p ~/.claude/skills
cp -r claude-code-tts/plugins/say/skills/say ~/.claude/skills/
```

Then add a `Stop` hook to `~/.claude/settings.json` that pipes Claude's final reply into `speak.sh` (needs `jq`):

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "jq -r '.last_assistant_message // empty' | bash ~/.claude/skills/say/speak.sh >/dev/null",
            "async": true
          }
        ]
      }
    ]
  }
}
```

- **Why `last_assistant_message`:** the Stop hook input carries Claude's final reply in that field. The [hooks docs](https://code.claude.com/docs/en/hooks) recommend it over reading `transcript_path` for read-aloud hooks, because the transcript file may not include the final message yet when Stop fires.
- **Why `"async": true`:** the hook runs in the background, so Claude never waits for the voice.
- **What you hear:** the raw reply (or only its `<spoken>` line in summary mode), with markdown stripped and capped at 600 characters by `speak.sh`, using `say` on macOS, `spd-say` or `espeak-ng` on Linux, and System.Speech on Windows. Parallel sessions queue instead of talking over each other.
- **Check it:** run `/hooks` in Claude Code to see the Stop hook listed, then ask Claude anything short.

## Summary mode: a short spoken summary of every reply, automatically

By default the Stop hook reads the start of the raw reply. Summary mode speaks a short summary of every reply instead, without typing `/say` and without an API key:

```bash
curl -fsSL https://raw.githubusercontent.com/heardlabs/claude-code-tts/main/install.sh | bash -s -- --summary
```

- **How it works:** it also adds a `UserPromptSubmit` hook, [`summary-mode.sh`](plugins/say/skills/say/summary-mode.sh). Claude Code adds that hook's output to Claude's context with each prompt ([hooks docs](https://code.claude.com/docs/en/hooks)). It asks Claude to end every reply with one line, `<spoken>...</spoken>`, of at most 35 words: which task, how it went, and who moves next. The Stop hook then speaks only that line.
- **No extra model call:** the same Claude turn writes the summary, so there is no second request and no key. The cost is a short instruction added to each prompt, and the summary line shows at the end of each reply.
- **If a reply has no `<spoken>` line,** the hook reads the reply as before (first 600 characters).
- **Turn it off:** run the installer again without `--summary`, or with `--uninstall` to remove everything it added.
- **Claude Code only.** In Codex, use `$say` for a spoken summary on demand.

## Let Claude Code speak to you, not just take voice input

Claude Code's `/voice` command is dictation: it turns your speech into a prompt and does not speak replies back. To hear Claude Code, use the `Stop` hook above, or type `/say` for a short spoken briefing (install below).

For short spoken updates from every Claude Code and Codex session on a Mac, with questions and approvals first, use [Parrot by Heard](https://heard.dev/?utm_source=github&utm_medium=organic&utm_campaign=say-skill) (heard.dev), the Mac app from Heard Labs. It runs on macOS 14 or later, and on Heard Power you can talk back.

## Play a sound or speak when Claude Code finishes a task

Just want a sound when Claude Code finishes or needs you, with no voice? Use [claude-code-sound-notification](https://github.com/heardlabs/claude-code-sound-notification), also from the Heard team: one install command adds a `Stop` and a `Notification` hook.

On OpenAI Codex CLI, [codex-sound-notification](https://github.com/heardlabs/codex-sound-notification) does the same with Codex's `notify` setting and a `PermissionRequest` hook.

For a fixed line instead of the whole reply, give `speak.sh` the text. Use this as the hook command in the same `Stop` block:

```json
"command": "bash ~/.claude/skills/say/speak.sh 'Claude is done' >/dev/null"
```

For a sound instead of a voice on macOS, use `afplay /System/Library/Sounds/Glass.aiff` as the command.

<div align="center">

<img src="plugins/say/.claude-plugin/icon.png" width="88" alt="">

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Claude Code](https://img.shields.io/badge/Claude_Code-skill_%2B_plugin-d97757)](#install)
[![Codex](https://img.shields.io/badge/Codex-skill-111111)](#install)
![macOS · Linux · Windows](https://img.shields.io/badge/macOS_%C2%B7_Linux_%C2%B7_Windows-supported-555555)
![No API key](https://img.shields.io/badge/API_key-none-2ea44f)

</div>

## /say: a short spoken summary instead of every word

**A `/say` skill that speaks a short summary aloud instead of reading every word: what this is, how it went, and who moves next.**

```text
> /say
speaking: In the billing service, the refactor is done and all tests pass.
          The schema migration is next, and it's your call whether to run it today.

> /say short
speaking: Billing refactor done, migration is your call.
```

### A briefing format, not a transcript

Reading an agent's reply aloud word by word is noise. `/say` makes the agent write a briefing for the ear first, always in the same three parts:

| Part | What it says | Example |
|---|---|---|
| **1. Context** | Which project or task, so you know which session is talking | "In the billing service," |
| **2. Outcome** | Done, failed, blocked or still going, plus the one fact that matters | "the refactor is done and all tests pass." |
| **3. Next action + owner** | What happens next and who does it. Never ends without an owner | "The migration is your call." / "I'll start the docs next." |

**When you have to act, you get what you need to act** without opening the terminal:

- **A decision:** the options, the one trade-off between them, and the agent's recommendation. *"Two fixes: raise the timeout, two minutes but the page stays slow, or add an index, an hour but under two seconds. I'd add the index. Your call."*
- **Something it needs:** exactly what, and where it goes. *"I need a Stripe test key in the env file to run the payment tests."*
- **An approval:** what will happen and the risk. *"I want to drop the old sessions table. It's backed up. Okay to go ahead?"*
- **Too many options to say:** the recommendation out loud, the full comparison on screen.

No code, file paths, URLs or markdown are read aloud. Numbers come out as words ("two tests failed", not "2/14").

Pick the length:

| Command | Length | What you get |
|---|---|---|
| `/say short` | up to 15 words (20 for a decision) | Context and next action, or the options in a word or two and the pick |
| `/say` | up to 35 words (50 when you must decide) | All three parts |
| `/say long` | up to 80 words | All three parts, plus the one risk you should know about, and full options for a decision |
| `/say <text>` | your text | Reads your text as is |

Codex uses `$say` the same way. You can also tell the agent "say it out loud when the tests finish".

## Features

- **A templated briefing, not a transcript.** Context, outcome, next action and owner, every time.
- **Built for decisions.** When it needs you, it says the options, the trade-off and its recommendation.
- **Three lengths.** `short`, normal and `long`, so a glance and a full update both work.
- **Parallel sessions take turns.** Several agents speaking at once queue up instead of talking over each other, and the context line tells you which one is talking.
- **Never blocks the agent.** Speech plays in the background, and the command returns at once.
- **On screen too.** The same briefing appears in the reply, so you can read it later.
- **Nothing to sign up for.** It uses the voice your computer already has. No account, no API key, no network.

## Install

**One command** (the skill plus the read-aloud `Stop` hook; add `--with-codex` for `$say` in Codex, or `--no-hook` for the skill alone):

```bash
curl -fsSL https://raw.githubusercontent.com/heardlabs/claude-code-tts/main/install.sh | bash
```

**Claude Code and Codex, as a personal skill by hand** (gives you `/say` and `$say`):

```bash
git clone https://github.com/heardlabs/claude-code-tts
mkdir -p ~/.claude/skills ~/.agents/skills
cp -r claude-code-tts/plugins/say/skills/say ~/.claude/skills/
cp -r claude-code-tts/plugins/say/skills/say ~/.agents/skills/
```

**Claude Code, `/say` as a plugin** (the command is then `/say:say`; for automatic summaries, install the [`spoken-summary` plugin](#hear-a-one-line-summary-of-every-reply-claude-code-plugin)):

```bash
claude plugin marketplace add heardlabs/claude-code-tts
claude plugin install say@heard-say
```

Then try `/say hello`. The first time, Claude Code asks before it runs the speech script: pick "Yes, and don't ask again".

## Supported systems

| System | Voice engine | Setup |
|---|---|---|
| macOS | `say` | Built in |
| Linux | `spd-say`, `espeak-ng` or `espeak` | `sudo apt install espeak-ng` |
| Windows / WSL | PowerShell `System.Speech` | Built in |

## Options

Set these in your shell profile:

| Variable | What it does | Example |
|---|---|---|
| `SAY_VOICE` | Voice name (`say -v '?'` lists them on macOS) | `Samantha`, `en-us` |
| `SAY_RATE` | Words per minute | `200` |

The script is [`speak.sh`](plugins/say/skills/say/speak.sh) and works on its own too: `bash speak.sh "deploy done"`.

## FAQ

**How do I make Claude Code talk out loud?**
Install the skill above and type `/say`. Claude writes a short spoken briefing (context, outcome, next action and owner) and your computer reads it aloud.

**How is this different from piping Claude's reply into a TTS command?**
A raw reply read aloud is long and full of code and paths. `/say` has the agent write a few words for the ear in a fixed format first, so you can tell at once which session it is, how it went, and whether it needs you.

**Does it work with Codex?**
Yes. Copy the skill into `~/.agents/skills` and type `$say` in Codex.

**Does it send my code anywhere?**
No. The text goes straight to your computer's built-in voice. Nothing leaves the machine.

**Can it speak automatically every time the agent finishes?**
Yes, with a Claude Code `Stop` hook. See [the Stop hook section](#make-claude-code-read-its-responses-out-loud-stop-hook) for the exact settings.

**Can it summarize every reply automatically, not only when I type /say?**
Yes. Install the [`spoken-summary` plugin](#hear-a-one-line-summary-of-every-reply-claude-code-plugin), or run the installer with `--summary`, and Claude ends each reply with a one-line spoken summary that the Stop hook reads aloud. See [summary mode](#summary-mode-a-short-spoken-summary-of-every-reply-automatically).

**Can I listen to Claude Code output instead of reading dense terminal text?**
Yes. `/say` gives you a short spoken briefing on demand, and the Stop hook above reads each final reply aloud as it lands.

## From the team behind Heard

A raw reply read aloud is often long and full of code. That is the gap `/say` fills for one session, and the gap [Parrot by Heard](https://heard.dev/?utm_source=github&utm_medium=organic&utm_campaign=say-skill) fills for many: this skill comes from the team behind Parrot by Heard (heard.dev), the Mac app from Heard Labs. Parrot follows your Claude Code and Codex sessions and tells you in a sentence or two when an agent finishes, fails or needs your approval, and you can talk back. The Mac app is a managed build. There is also a separate [open-source engine (Apache 2.0)](https://github.com/heardlabs/heard) you can build yourself, which runs fully local with Kokoro text-to-speech.

## Tests

- `bash tests/install.test.sh`: 34 checks on `install.sh` (merges without overwriting, backs up first, safe to run twice, replaces the hand-written hook instead of adding a second voice, summary mode on and off, leaves a `say` skill it did not install alone, uninstall restores your hooks exactly). Runs in CI.
- `bash tests/speak.test.sh`: 21 checks on the speech script with fake voice engines (engines and options, stdin, markdown stripping, the `<spoken>` summary line, length cap, background playback, queueing without overlap, stale locks). Runs in CI.
- `bash tests/plugin.test.sh`: 36 checks on the `spoken-summary` plugin with fake voice engines (what it registers, speaks only the summary line, one voice together with every form of the installer's hook, exit 0 on malformed input, no `jq` or no voice engine). Runs in CI, started by `tests/install.test.sh`.
- `node tests/eval/run.mjs`: briefing quality. 17 scenarios (done, failed, blocked on a secret, two, three and six-option decisions, destructive approval, path-heavy and number-heavy updates, all three lengths, literal text). Each runs a real headless Claude Code session with the skill, captures what it says, checks word limits and that no paths, URLs or code are read aloud, then a judge model grades context, outcome, owner, whether you could act on it, and faithfulness. Needs the `claude` CLI.

## License

[MIT](LICENSE)
