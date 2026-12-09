# AI Usage Radar

Usage, cost and subscription quotas of your AI coding agents, for Windows and macOS. Formerly
Agent Burn Windows: an unofficial fork of [Agent Burn](https://github.com/Melvynx/agent-burn) by
[Melvynx](https://github.com/Melvynx). The Windows app in `apps/windows/` is written for this
fork, the macOS app in `apps/macos/` started as Agent Burn's own macOS app, and the CLI in
`rust/` comes from Agent Burn and is changed here. Upstream changes were last merged on
17 November 2026; later ones are not merged automatically.

Both apps read Claude Code, Codex, OpenCode and the other supported harnesses, and show usage,
cost and subscription quotas, with their history and a forecast until the reset:

- **AI Usage Radar for Windows** reads native Windows and, if you use it, WSL, for each
  environment or for the whole computer;
- **AI Usage Radar for macOS** reads this Mac, from a window or from the menu bar.

From copies of their files, both can also add the usage and cost of your other computers, a
Windows PC or a Mac, and of a Hermes server ([Other devices](#other-devices)). They run the
CLI from `rust/` and render its JSON. The cost calculation is Agent Burn's; this fork changes
the CLI in these places:

- the Codex 5-hour window, and the end of the Claude Code sign-in and of the Codex access, in
  the quota reading;
- each model's reference rates in the JSON summary, and a flag when the current prices could
  not be downloaded;
- Codex Auto-review shown under its own name and priced as the model OpenAI announced for it,
  instead of the latest GPT model;
- a switch that stops it from renewing the Claude Code sign-in, and a renewal that keeps a WSL
  sign-in file private;
- extra Claude Code and Codex data folders, added in the app's settings;
- an updated TLS stack.

![Overview of Windows and WSL together](apps/windows/docs/overview.jpg)

More screenshots are in the [Windows app's README](apps/windows/README.md).

## Download

| App | Download | What changed |
| --- | --- | --- |
| Windows 10 or 11, x64 | `AI.Usage.Radar_<version>_x64-setup.exe` from the [latest release](https://github.com/scarlabeboy/ai-usage-radar/releases/latest) | [CHANGELOG](apps/windows/CHANGELOG.md) |
| macOS 14 or newer, Apple Silicon | `AI-Usage-Radar-macOS.zip` from the [macOS release](https://github.com/scarlabeboy/ai-usage-radar/releases/tag/macos) | [CHANGELOG](apps/macos/CHANGELOG.md) |

Each app updates itself from this repository's releases, and installs an update only once its
signature is checked and you agreed. Neither app is signed by Microsoft or notarized by Apple,
so the first launch needs one more step: see [Installing](#installing).

- Windows app: [`apps/windows/`](apps/windows/README.md) (Tauri v2, React, TypeScript)
- macOS app: [`apps/macos/`](apps/macos/README.md) (SwiftUI)
- Original project, CLI and macOS app: [Agent Burn](https://github.com/Melvynx/agent-burn),
  [agent-burn.melvynx.dev](https://agent-burn.melvynx.dev).

Status: in development (0.x).

## Requirements

### Windows

- Windows 10 or 11, 64-bit (x64).
- Microsoft Edge WebView2, which Windows 11 includes and Windows 10 gets with Microsoft Edge.
  If it is missing, the installer downloads it, which needs an Internet connection.
- At least one supported harness used on this computer, so there is something to show.
- **For the Claude quota**, Claude Code's `claude` command, signed in once on that environment
  (Windows, or each WSL distribution): it stores `~/.claude/.credentials.json`, which the app
  reads. The Claude desktop app alone does not store it, so install Claude Code and run `claude`
  once to sign in. If you then only use the Claude apps, also turn on **Renew the Claude Code
  sign-in** (see Privacy), or the quota is lost a few hours later. Even renewed, the sign-in
  ends about four weeks after `/login`; then run `claude` and `/login` again in that
  environment (Windows or the WSL distribution named). The app warns three days before while it
  reads the quota (not in offline mode), when the sign-in file gives that date.
- **For the Codex quota**, Codex signed in on that environment (`~/.codex/auth.json`). Its
  access lasts about ten days from its last renewal, and only Codex renews it, when it starts
  once that renewal is eight days old. If Codex is not started in an environment by then, the
  quota stops there until you start `codex` again (or `codex login`). The app warns two days
  before, and says when it has expired.
- **WSL is optional.** On Windows alone, the app reads your Windows harnesses. If you have WSL
  distributions, it can read them too; that can be turned off in the settings.

### macOS

- macOS 14 (Sonoma) or newer, on a Mac with Apple Silicon (M1 or later).
- At least one supported harness used on this Mac.
- **For the Claude quota**, Claude Code signed in on this Mac: the app reads its sign-in from
  the login keychain (item `Claude Code-credentials`), so macOS may ask you to allow it.
- **For the Codex quota**, Codex signed in on this Mac (`~/.codex/auth.json`), with the same
  ten-day access as on Windows.

## Installing

### Windows

The installer is not signed with a Windows code-signing certificate, so Windows SmartScreen
may show "Windows protected your PC". Click **More info**, then **Run anyway**. It installs
for your user only, without administrator rights. Updates are signed: the app checks the
signature before installing one, and never installs without your click.

### macOS

The app is not notarized by Apple, which needs a paid Apple Developer account, so macOS blocks
its first launch. Once allowed, it opens normally, and its updates are checked against the
release key, as on Windows.

1. Download `AI-Usage-Radar-macOS.zip` from the
   [macOS release](https://github.com/scarlabeboy/ai-usage-radar/releases/tag/macos), unzip it
   and move **AI Usage Radar.app** to the **Applications** folder.
2. Open it. macOS says it could not verify the app: click **Done** (or **OK**), not **Move to
   Trash**.
3. Open **System Settings › Privacy & Security**. Near the bottom, under Security, a line says
   AI Usage Radar was blocked: click **Open Anyway**, then confirm with your password or Touch
   ID.
4. Open the app again and click **Open Anyway** in the last dialog. This is needed only once.

On macOS 14, right-clicking the app in Finder, choosing **Open**, then **Open** in the dialog
does the same. If macOS says the app "is damaged and can't be opened", the download kept a
quarantine flag that the steps above do not lift; remove it in Terminal, then open the app:

```sh
xattr -dr com.apple.quarantine "/Applications/AI Usage Radar.app"
```

## Privacy

Everything is computed on your computer. There is no account, no analytics and no telemetry,
and your prompts, conversations and file paths never leave the machine.

**What the app reads**, on Windows and inside your WSL distributions: the local usage logs of
the supported harnesses (Claude Code, Codex, OpenCode, Cursor…), and, for the subscription
quotas, the sign-in each harness already stored (for example `~/.claude/.credentials.json` or
`~/.codex/auth.json`). It also reads the Claude Code and Codex folders you add in Settings ›
Devices › Data folders, for usage only, and the copies you put in the folders of Settings ›
Devices › Other devices. By default it never writes to those files, and never renews a sign-in.
One setting, off by default, changes that for Claude Code: **Renew the Claude Code sign-in**
lets it renew an expired sign-in in `~/.claude/.credentials.json`, as Claude Code itself does.
Turn it on only if you use the Claude apps without the `claude` command: the apps never renew
that file, so the Claude quota is otherwise lost a few hours after your last `claude` run. The
renewal replaces the stored token, which can sign out a `claude` command open at the same time.

**What it sends, and where**:

| Server | Why | What is sent |
| --- | --- | --- |
| `api.anthropic.com` | Claude Code quota | Your Claude Code access token |
| `platform.claude.com` | Claude Code sign-in renewal | Your Claude Code refresh token, only if **Renew the Claude Code sign-in** is on |
| `chatgpt.com` | Codex quota | Your Codex access token |
| `api2.cursor.sh` | Cursor usage | Your Cursor access token and the dates of the period read, when a Cursor sign-in is found |
| `raw.githubusercontent.com`, `models.dev` | Current model prices | Nothing but the download request |
| `github.com` | Update check and download | Nothing but the download request |

Each token goes only to the service that issued it, along with the usual request headers
(including the CLI's version). Quotas can be turned off on their own in the settings.
**Offline mode** stops all of the above from starting, the automatic update check included
(a request already under way finishes); prices then come from a copy embedded in each
release.

**What it writes**:

- its settings and history in `%LOCALAPPDATA%\dev.scarlabeboy.aiusageradar`;
- short-lived scan files in `%TEMP%\ai-usage-radar`, among them the copy of a Hermes
  database it scans (never the folder of another device), and the installer of each update in
  `%TEMP%\ai-usage-radar\updates`, emptied at the next launch;
- the CLI's cache of the last Claude quota reading, `~/.cache/ai-usage-radar/claude-usage.json`,
  in your Windows user folder and in the home folder of each WSL distribution it reads (up to
  0.9.1 it was `~/.cache/agent-burn`, left as it is);
- only if you turn on "Renew the Claude Code sign-in", the renewed sign-in in
  `~/.claude/.credentials.json`, on Windows and in each WSL distribution it reads;
- only if you turn on "Start with Windows", an entry in your user's startup programs (never
  the whole computer's, even when the app runs as an administrator).

Nothing else is changed in your WSL distributions; "Kept running" only keeps WSL awake while
the app is open. The uninstaller does not remove the CLI's cache files.

The above describes the Windows app. The macOS app follows the same rules: it reads the same
logs on the Mac and contacts the same servers, Claude's sign-in coming from the keychain. It
keeps its data in `~/Library/Application Support/AI Usage Radar`, and its updates come from the
`macos` release. Its optional background agent, which reads the quotas every minute after the
app quits, is described in its [README](apps/macos/README.md#data).

## Other devices

Both apps can show the usage and cost of other computers next to this one's (Settings ›
Devices › Other devices on Windows, up to 10; Settings › Other devices on a Mac). They never
connect to them: they read copies of their files that you put in a folder of this computer (a
synced folder, a network share…), at launch, at each automatic refresh and with ⟳. Making those
copies is up to you, with the tool of your choice.

![All devices: this computer and another PC added up](apps/windows/docs/devices.jpg)

- **Another Windows PC running AI Usage Radar**: copy its `daily-metrics.json` and
  `report-cache.json`, which are on that PC in
  `%LOCALAPPDATA%\dev.scarlabeboy.aiusageradar\archive`. The app shows its Windows and WSL
  figures, kept in memory only. It reads only that PC's own sources, never the devices that PC
  shows itself, so two computers that read each other are not counted twice.
- **A Mac running AI Usage Radar for macOS**: copy the same two files, which are on the Mac in
  `~/Library/Application Support/AI Usage Radar`. The Windows app lists it as Name · macOS
  (choose the Mac kind); the macOS app reads a PC and a Mac with the same kind.
- **A Hermes server**: put in the folder a copy of its database made on the server with
  `sqlite3 ~/.hermes/state.db ".backup state.db"`, not a copy of the file in use. The app scans a
  copy of it with the CLI and keeps its days in its history, like this computer's, so they stay
  when the copy is replaced.

The Windows app's side bar then has **All devices**, which adds everything up, **Other
devices**, which adds up the others (its arrow shows or hides each of them), and **Current
device**: this computer with its Windows and WSL pair. Another device shows usage and cost only: no quota, subscription or sign-in (All
devices keeps this computer's quotas). Another PC's files only
hold its last full report and its daily totals, so a chosen period shows its totals without
the per-model detail; a Hermes copy is scanned for each period.

A device's figures are as recent as its last copy, whose date its page gives. When the copy is
more than 2 days old or could not be read, an orange clock marks the device in the side bar and
a notice says so; the figures shown are then those of the last read that worked.

## Moving from Agent Burn Windows

AI Usage Radar is the new name of Agent Burn Windows. The update installs it as a new app,
next to the old one, which you then uninstall with one click:

- On its first launch, AI Usage Radar copies your settings and history from Agent Burn
  Windows. If the old app started with Windows, the new one does instead: only one of them
  starts, as both would read your quotas online.
- Until you uninstall Agent Burn Windows, both apps are installed. Avoid running both.
- While Agent Burn Windows is still installed, AI Usage Radar shows a notice with an
  "Uninstall the old app" button. It opens the old app's own uninstaller.
- When the notice says your settings and history were copied, you can tick "Delete the
  application data" in that uninstaller. Left unticked, the old data folder
  (`%LOCALAPPDATA%\dev.scarlabeboy.agent-burn-windows`) stays as a backup.
- If Agent Burn Windows was pinned to the taskbar, pin AI Usage Radar again: Windows does not
  let an app pin itself.
- The update installs AI Usage Radar into the default folder (`%LOCALAPPDATA%\AI Usage Radar`),
  even if Agent Burn Windows was in a folder you chose; from 0.9.2 the notice says so. To move
  it, see below.

### Moving AI Usage Radar to another folder

Your settings and history are not in the install folder, so they stay. The installer's pages
may be in French; their French labels are given in brackets.

1. If you want AI Usage Radar where Agent Burn Windows was, uninstall Agent Burn Windows
   first. Never install into a folder the old app still uses: both put an `uninstall.exe` there.
2. Quit AI Usage Radar (notification area icon › **Quit**).
3. Download `AI.Usage.Radar_<version>_x64-setup.exe` from the
   [latest release](https://github.com/scarlabeboy/ai-usage-radar/releases/latest) and run it.
4. On its first page, choose **Uninstall AI Usage Radar** (« Désinstaller AI Usage Radar »)
   when the same version is installed, or **Uninstall before installing** (« Désinstaller avant
   d'installer ») when an older one is. Not the other choice, ticked by default: it would leave
   a second copy behind.
5. In the uninstaller that opens, leave **Delete the application data** (« Supprimer les
   données de l'application ») unticked: it would erase your settings and history.
6. Choose your folder on the next page and finish the installation.
7. If the app started with Windows, turn **Start with Windows** back on in Settings ›
   General › Startup and taskbar: the uninstall removes it. If it was pinned to the taskbar, pin it again.

## Uninstalling

**Windows**: uninstall "AI Usage Radar" from Windows Settings › Apps. The uninstaller removes
the startup entry, and offers to delete the app data (settings and history) too.

**macOS**: first turn off **Launch at login** and **Collect quotas every minute** in Settings ›
Background, which removes the login item and the background agent, then quit the app and move
it from Applications to the Trash. Its data stays in `~/Library/Application Support/AI Usage
Radar`; delete that folder too to remove your settings and history.

Your harnesses and their sign-ins are left as they were.

## Feedback

Bugs and ideas are welcome in the
[issues](https://github.com/scarlabeboy/ai-usage-radar/issues/new/choose); see
[CONTRIBUTING](.github/CONTRIBUTING.md). A security problem should be reported privately: see
[SECURITY](.github/SECURITY.md).

Licensed under MIT, like the original project ([LICENSE](LICENSE)). The WSL distribution
logos come from [Simple Icons](https://simpleicons.org) (CC0) and remain the marks of their
owners. The Debian logo is the [Debian Open Use Logo](https://www.debian.org/logos/) by Raul
Silva, Copyright (c) 1999 Software in the Public Interest, Inc., released under the LGPL v3 or
later or [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/); the app draws it in a
single color, and that version is shared under the same terms. The Arch Linux logo keeps its ™
sign, as the [Arch Linux trademark policy](https://terms.archlinux.org/docs/trademark-policy/)
asks. Kali Linux™ is a trademark of OffSec Services Limited. Tux was drawn by Larry Ewing with
The GIMP.

The agent logos (Claude Code, Codex, Gemini CLI, Cursor and the others) remain the marks of
their owners; they only identify the agents the app reads and imply no endorsement. AI Usage
Radar is not affiliated with any of their publishers.
