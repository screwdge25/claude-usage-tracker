<p align="center"><img src="icon.png" width="96" alt="Claude Usage Tracker"></p>

# Claude Usage Tracker

A small, local, **no-login** tracker for your Claude **Pro / Max** plan usage on Windows.
claude.ai only shows you the current week. This keeps the history: a desktop card with a countdown,
a dashboard with a calendar, a monthly "Wrapped", and a one-file CSV export.

<p align="center">
  <img src="docs/dashboard.png" width="560" alt="Dashboard">&nbsp;
  <img src="docs/wrapped-cover.png" width="200" alt="Wrapped cover">&nbsp;
  <img src="docs/wrapped-finale.png" width="200" alt="Wrapped verdict">
</p>
<p align="center"><sub>Screenshots use the built-in demo data (made-up numbers).</sub></p>

## What is it for?

- See how much of your weekly and 5-hour session allowance you use, day by day and month by month, and keep it as history.
- Find out **which projects** you work on most, what Claude actually did for you (edits, commands, searches), how long your sessions are, and where your tokens go.
- See how your usage splits between **Claude Code and everything else** (chats, other tools), and add your claude.ai / Desktop chats from a data export.
- Get a Spotify-style **Wrapped** at the end of each billing month: busiest day, busiest hour, longest streak, biggest project, and a verdict on how it compares with your other months.
- Export everything (days, weeks, months, billing periods) into one CSV for your own spreadsheets.

## Where the data comes from (sources)

Everything is read from your own computer. Nothing is sent anywhere, and nothing here talks to claude.ai.

| Source | What it gives | Used for |
| --- | --- | --- |
| Output of the official command `claude -p "/usage"`, run every 30 minutes | weekly % and 5-hour session %, plus the reset times | the usage history, calendar, countdown, auto-detected weekly reset |
| Claude Code's local logs, `~/.claude/projects/**/*.jsonl` | **counts only**: tokens, prompts, tool calls, edits, sessions, project folder names | tokens, projects, "what Claude did", sessions |
| Claude Code's local `~/.claude/stats-cache.json` (the data behind its `/stats` screen) | daily messages, sessions, tool calls, longest session | older months and a cross-check |
| Your claude.ai data export (optional, you import it yourself) | **counts only**: chats and messages per day | the chats section, a Wrapped slide, the CSV |
| Your settings, `data/config.js` | weekly reset override, billing renewal dates | billing-month "Wrapped" |

**No password, cookie, session key or token is read, stored or sent.** The tracker never stores prompt text or code, only counts.
The usage percentages (`/usage`) cover **all** your Claude use. The detailed counts (tokens, projects, activity) come from Claude Code's logs, so they cover Claude Code in the terminal, in VS Code and in the Desktop app's Code tab. Normal chats on claude.ai or in the Desktop app leave no such logs and are not included in those counts.

## Install

You need **Windows 10/11** and [Claude Code](https://claude.com/product/claude-code) installed and signed in to your plan
(test it: `claude -p "/usage"` should print your usage). Pick one of the three ways. The portable zip is the safest to start with: it holds only readable scripts.

### Option 1: portable zip (recommended)

1. Download `ClaudeUsageTracker-portable.zip` from [Releases](../../releases) and unzip it **where you want to keep it**
   (for example `D:\Tools\ClaudeUsageTracker`). Your data is saved in a `data` folder next to the scripts.
2. Right-click **`portable-setup.ps1`** and choose **Run with PowerShell** (on Windows 11: Show more options first). It registers the recorder, the card and the token counter so they run from that folder.
3. To remove: right-click `portable-remove.ps1` and choose **Run with PowerShell**. Your `data` folder stays, so delete it yourself if you want it gone.

If you move the folder later, run `portable-setup.ps1` again. Nothing is copied to other places on your disk.

### Option 2: installer `.exe` (not on the Releases page for now)

The installer is **not published on Releases at the moment**: some antivirus programs flag the unsigned file with a generic "Evo-gen" label (see "Is it safe?" below).
Build it yourself with `bash installer/build.sh` (needs Go 1.21+), or use the portable zip. Once built:

1. Run `dist\ClaudeUsageTracker-Setup.exe`.
2. Windows may say "Windows protected your PC" because the file is not code-signed (that costs money and this is a hobby project):
   click **More info**, then **Run anyway**.
3. Done. The card appears on your desktop and starts with Windows. The Start Menu gets *Claude usage widget*, *dashboard*,
   *Wrapped* and *Uninstall* (also listed in Windows Apps & features).

It installs for your user only (`%LOCALAPPDATA%\Claude Usage Tracker`), needs no admin rights, and runs the readable scripts from this repo.

### Option 3: from source (PowerShell 5.1)

Clone or download this repo, then in the folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1          # recorder, then opens the dashboard
powershell -ExecutionPolicy Bypass -File .\install-widget.ps1   # desktop card (starts with Windows)
powershell -ExecutionPolicy Bypass -File .\install-tokens.ps1   # token and activity counting (hourly)
powershell -ExecutionPolicy Bypass -File .\install-refresh.ps1  # dashboard buttons (Refresh stats, Import chats)
```

Remove with the matching `uninstall*.ps1`. Build the installer yourself with `installer/build.sh` (needs Go 1.21+),
and the zip with `installer/build-portable.sh`.

## Refresh stats

The data updates by itself (usage every 30 minutes, tokens and activity every hour). To update right now:

- **Dashboard:** the **Refresh stats** button takes a fresh usage reading, recounts tokens and activity, then reloads the page.
  Your browser may ask to open "Console Window Host" (Windows' name for the program that starts the tracker hidden): allow it (tick "always allow" if you like).
- **Desktop card:** the round arrow in the header, or right-click, **Refresh stats now** (same in the tray menu).

How the dashboard button works: the installer registers a small `claudeusage://` link for your user. It only accepts two requests,
`refresh` and `import` (chat counts), and runs `handle-url.ps1` from this folder. It cannot run anything else and sends nothing out.
Remove it with `uninstall-refresh.ps1`. In the manual install, add it with `install-refresh.ps1`.

## Chats from claude.ai and the Desktop app (optional)

Normal chats leave no files on your computer, so they only show up in the usage percentages. To add them to the history:

1. In claude.ai or the Desktop app open **Settings, Privacy, Export data**. An email with a download link arrives after a while.
2. On the dashboard click **Import claude.ai export** and choose the `.zip` (or `conversations.json`).
3. The file is read in your browser on your computer. Only **counts per day** (new chats, messages you sent and received) are saved to `data/chats.js`,
   never the text of your chats. It shows up in the chats section, in Wrapped and in the CSV.

An export is a snapshot. Import a new one now and then to bring it up to date (it replaces the old one).

## The desktop card

A small always-there card with your weekly use, a bar that goes from green to red as you near the limit,
a countdown to the reset and today's use. The arrow expands it for more. A gold sparkle appears when a month finishes
and your Wrapped is ready. It also lives in the notification area (the `^` next to the clock): left-click brings it back,
right-click gives you show/hide, settings, dashboard, Wrapped, always on top and exit.

## Settings

Click the gear on the desktop card (or right-click, **Settings...**).

| Setting | What it does |
| --- | --- |
| Weekly reset | **Auto** (default) reads the day and time from Claude's own `/usage` text, so it is right for every account and time zone. Or set a day and time by hand. |
| Billing renewals | Pick the dates your plan renewed in a calendar (the last two or three are enough); they are saved as e.g. `2026-11-26, 2026-12-30`. Wrapped "months" run from one renewal to the next and are projected monthly after the last one. Empty = calendar months. |

Settings are stored in `data/config.js`, which you can also edit by hand:

```js
window.CONFIG={"resetMode":"auto","resetDay":5,"resetHour":2,"resetMinute":0,"cycleDay":1,"renewals":["2026-11-26","2026-12-30"]};
```

`resetDay` is 0 (Sunday) to 6 and is only used when `resetMode` is `"manual"` or detection has not worked yet.
`cycleDay` is the day of month used when there are no renewal dates.

Claude's billing date cannot be read without your login, so it is entered once instead.

## Export

**Export everything (CSV)** on the dashboard saves one file, `claude-usage-all.csv`. `row_type` says what a row is:
`day`, `week` (from your weekly reset), `month` (calendar) and, if you set renewal dates, `billing_period`.
Columns: readings, active days, session use (% and full sessions), average per active day, highest session,
weekly allowance used and weekly peak, busiest hour and busiest day, first/last reading, gap flag,
tokens (input, output, cache write, cache read, fresh total), top model and `api_cost_usd` (see below).
Token columns are filled when the token tracker is installed. Filter by `row_type` in Excel or Sheets.

## Activity (projects, tools, sessions)

`activity.ps1` (run by the same hourly task as the token counter) reads Claude Code's local logs and keeps **counts only**,
never prompt text or code:

- prompts, tool calls, file edits, commands run, files read, searches, web, agents
- lines added and removed by edits (estimated from the edit calls)
- tokens and activity **per project** (the folder name Claude Code ran in) and per entry point (terminal / VS Code)
- sessions: start, end, active minutes (gaps over 10 minutes do not count), prompts

It also copies the numbers behind Claude Code's `/stats` screen (`~/.claude/stats-cache.json`: daily messages, sessions,
tool calls, longest session). Claude Code keeps that file longer than the transcripts, so it covers older months.
It can lag behind (the dashboard shows when it was last updated).

Output: `data/activity.csv`, `data/sessions.csv`, `data/activity.js`, `data/cc-stats.js`. They show up in the dashboard
("Projects and activity"), in Wrapped (main project, what Claude did, longest session) and in the CSV export.
Project names are your folder names, so check screenshots before sharing them.

## What it would have cost (API prices)

The dashboard ("Projects and activity", **What it would have cost on the API**), Wrapped (a slide called "If it were the API") and the CSV (`api_cost_usd`)
price your Claude Code tokens at Anthropic's published API list prices, per model, and compare that with your plan price.
Your plan is a flat price, so you do not pay this. It is just a way to see what the usage is worth.

- It uses the per-model token counts the tracker already keeps (input, output, cache write, cache read). Cache writes are priced at the 5-minute rate.
- The price table is at the top of `common.js` (checked December 2026, from Anthropic's pricing page). If prices change, edit it. Unknown model names use the closest known price.
- Your plan price defaults to 20 (USD per month). Change it with `planPrice` in `data/config.js`, for example `window.CONFIG = { planPrice: 17 };` (keep your other settings in that object).
- Claude Code only, like the token counts. Chats on claude.ai are not in it.

## What the numbers mean

- **Claude Code vs everything else:** the usage meter counts all your Claude use, but only Claude Code leaves logs. A rise of the session meter
  counts as "Claude Code" when Claude Code was active in the hours it could have happened in, otherwise as "chats and other". It is an estimate:
  hours with both count as Code, so Code is slightly overstated. It starts from your oldest Claude Code log.
- The weekly percentage from `/usage` is a whole number, so small use does not move it.
  "Today" and "this month" are therefore the sum of how far the 5-hour **session** meter rose
  (100% = one full session). The weekly figure is kept as a second column.
- Readings are 30 minutes apart, so hourly stats are estimates.
- Tokens and activity come only from Claude Code (terminal, VS Code, the Desktop app's Code tab). Normal chats on claude.ai or in the Desktop app are not included. The usage percentages do include them.

## Files

| File | Purpose |
| --- | --- |
| `collect.ps1` | one reading: runs `/usage`, saves `readings.csv`, `readings.js`, `state.js` |
| `refresh.ps1`, `handle-url.ps1`, `install-refresh.ps1` | the Refresh stats button and the chat import link (`claudeusage://`) |
| `tokens.ps1`, `activity.ps1` | token counts, projects and sessions from the local Claude Code logs |
| `widget.ps1` | desktop card, tray icon, settings window |
| `dashboard.html`, `wrapped.html`, `common.js` | the pages (static, they open in your browser) |
| `install*.ps1`, `uninstall*.ps1`, `make-shortcuts.ps1` | scheduled tasks, Startup and Start Menu shortcuts |
| `portable-setup.ps1`, `portable-remove.ps1` | right-click, Run with PowerShell: setup and removal for the portable zip |
| `installer/` | source of the Setup `.exe` (Go, standard library only) and the build scripts |
| `data/` | your data and settings (kept out of Git on purpose) |

## Is it safe? (SmartScreen and antivirus warnings)

The installer `.exe` is **not code-signed** and is a brand-new file nobody has run yet, so Windows SmartScreen and some antivirus programs (Norton, Avast, AVG and others)
may warn about it or quarantine it, often with a generic name like "Evo-gen" or "Gen". That is a reputation and heuristic guess, not a finding.
The installer does things that heuristics watch for: it creates scheduled tasks, writes to your user registry and starts PowerShell scripts.

What it does and does not do:

- It never connects to the internet, never asks for your login or session key, and stores counts only (no prompt text, chat text or code).
- The only command it runs for data is your own `claude -p "/usage"`, plus reading Claude Code's local logs in `~/.claude`.
- Everything is plain text in this repository: the PowerShell scripts, the dashboard and the installer source (`installer/main.go`, which has no networking code).

Check it yourself before running anything:

1. Compare the SHA-256 of the download with the `.sha256` file on the release page: `Get-FileHash .\ClaudeUsageTracker-Setup.exe`.
2. Upload the file to virustotal.com. A couple of generic heuristic hits are common for unsigned installers. A named malware family is not: do not run it then, and open an issue.
3. Prefer not to run an `.exe` at all? Use the **portable zip**. It contains only the readable scripts, and you can read them first.
4. Or build the installer yourself from source: `bash installer/build.sh` (needs Go).

If your antivirus quarantines a file, restore it only after the steps above, and exclude that one file, not a whole folder. Report false positives to your antivirus vendor.

## Limits

- Windows only (PowerShell + WPF). The scripts are plain ASCII on purpose, for Windows PowerShell 5.1.
- It relies on the text format of `claude -p "/usage"`, which Anthropic can change. If readings stop,
  look at `data/errors.log` and open an issue with that line.
- Claude's billing date cannot be read without logging in, so you enter your renewal dates once in Settings. The weekly reset is detected automatically.
- Unofficial and **not affiliated with Anthropic**. It only runs the official `claude` command the way you would by hand.
  Check Anthropic's current terms yourself if that matters for your account.
- Try it with made-up data: open `dashboard.html?demo` or `wrapped.html?demo`.

## Notes from the author

This little app started from curiosity and just for fun. I wanted to watch my own progress and my Claude usage with a real
history behind it, not only the current week. Along the way it grew: it also shows which projects you spend the most time on,
what eats your tokens, and gives you a Wrapped at the end of the month. It is a hobby project made together with Claude,
shared as is. It works on my machine and hopefully on yours. If something breaks, tell me. Ideas and pull requests are welcome.

## Author

Made by **screwdge25**.

## License

MIT, see [LICENSE](LICENSE).
