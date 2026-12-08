# AI Usage Radar for macOS

Native SwiftUI dashboard and menu-bar app, backed by the Rust `ai-usage-radar-cli`.
macOS 14 or newer. It started as the macOS app of Melvynx's Agent Burn (MIT) and is
being adapted to AI Usage Radar; it is not released yet.

The Codex and Claude menu-bar tabs focus on remaining quota, its reset time, and
a compact usage forecast. Expand **Usage details** for spend, plan pricing, and
top models. Saved readings and update failures remain visible beside the quota.

## Install

There is no download yet: build the app from source (below), move
`dist/AI Usage Radar.app` to Applications, and open it. No Node.js installation
is needed.

A downloaded version will come as a zip from this repository's `macos-v…`
releases: unzip it and move `AI Usage Radar.app` to Applications. As it is not
notarized, macOS blocks its first launch: open **System Settings › Privacy &
Security** and click **Open Anyway**. Later versions install themselves through
the app's updates. Enable **Settings → Startup → Launch at login** to start automatically
when you sign in. Registration uses macOS Login Items; any required approval is
shown in Settings. Disable the option to remove the login item. Menu-bar-only mode
is respected at startup.

Use Settings to configure sources. The menu-bar percentage can show Codex, Claude, or Cursor remaining
quota; change it from the percentage menu or **Settings → Menu bar quota**. Enable **Settings → Appearance → Menu bar only** to hide the app from
the Dock and Command-Tab. The preference survives restarts; the dashboard and
Settings remain accessible from the menu-bar icon. Disable it to restore Dock
visibility.

The radar logo is shared by Finder, the Dock, Command-Tab, window icons, and the
menu bar, including when running through Swift Package Manager. It is the Windows
app's icon placed on Apple's icon grid (824 px inside 1024 px); the 1024 px source
is `Assets/Logo/AI Usage Radar.png`.

## Build and test

From this directory:

```sh
./build.sh
open 'dist/AI Usage Radar.app'
swift test --disable-keychain --disable-xctest
```

Xcode 16 or newer and Rust are required; the Rust version is pinned by
`rust-toolchain.toml` at the repository root. `just build` and `just test` run the
same commands. Swift dependencies are pinned in Package.resolved. The default build
is ad-hoc signed for local development.

To try a change without touching an installed copy, build the test app. It has its
own bundle identifier (`dev.scarlabeboy.aiusageradar.test`), settings, data folder
(`~/Library/Application Support/AI Usage Radar Test`) and background agent. It
registers that agent on launch unless told not to:

```sh
./build.sh --test
defaults write dev.scarlabeboy.aiusageradar.test backgroundQuotas -bool false
open 'dist/AI Usage Radar Test.app'
```

## Data

Period changes immediately filter saved daily totals. Missing model detail loads
in the background without disabling the selector. Recent reports are reused, and
rapid changes load the latest selected period. Harness tabs read only their own
source; General reads all sources. Automatic refresh maintains history and recovery
files without dashboard controls. If a refresh fails, saved data stays visible.

**Refresh** (⌘R, footer and toolbar) reloads reports and live quotas. **Check
live usage now** (⇧⌘R, the gauge button, or **Check now** on the Claude card)
is a hard refresh: it waits for any running collection, bypasses shared
readings, and retries every fallback. By default the app does not renew Claude
Code's sign-in: it runs the CLI with `AI_USAGE_RADAR_NO_RENEW=1`, as the Windows
app does, because a renewal can sign out a running `claude` command. When the
sign-in has expired, run `claude` and `/login`. **Settings → Data → Renew the
Claude Code sign-in** lets the app and its background agent renew it, which keeps
the Claude quota readable if you only use the Claude apps.

Codex, Claude, and Cursor promotional-credit quotas are collected every minute by a macOS background agent,
even after the app quits. Enable or disable this in **Settings → Background quota
history**; allow background activity in macOS Settings if requested. The agent
reads live provider counters independently of full spend reports and cached mode.
Collection resumes after sleep or login. During outages, the last valid reading
and its timestamp remain visible; missed measurements are not fabricated.

`quota-archive.json` keeps collected quota readings without expiration, with a
previous valid `.bak` copy. Existing `quota-history.json` is preserved as a saved
reading fallback. `quota-collector.json` contains source paths, never credentials.

`usage-journal.json` keeps changed report snapshots per source. If both
`report-cache.json` and its `.bak` are unreadable, the journal rebuilds daily graphs
and model totals. Quota screens count scheduled and possible resets from remaining
jumps, and show Codex banked rate-limit resets when the live meter
reports them. **Reset to date** filters spend from the current cycle start.
The Claude dashboard shows the same live account meters Claude Code reports:
session remaining, weekly remaining, scoped model weeks, and extra-usage
credits when Claude returns them. The Codex and Claude dashboard quota card
shows when the current weekly limit started and how much of it has been used,
next to the reset time. Cursor uses that same remaining chart while promotional
credits are burning, then the daily spend chart with All models and Cursor models
filters once those credits are gone. It also
crosses live used percent with API-equivalent spend for an average $ / %,
and logged tokens with spend for tokens / $. The cycle
chart starts the recorded line at that limit and can show the current cycle
until reset, reset to today, today, the last 7 days, or the last 30 days. That
picker does not change the spend period.

Metrics are stored under `~/Library/Application Support/AI Usage Radar/`, apart
from Agent Burn's folder; nothing is copied from it.
`metrics-history.json` keeps days providers stop returning. Days still present
in an all-time snapshot follow that latest report, so a stale `today` or
`month` cache cannot double the same day's spend. Filtered period snapshots
only fill missing dates. There is no expiration. Its `.bak` is the previous valid copy. No prompts or
conversations are archived. Back up this directory to protect against disk loss.
Old data absent from every source cannot be reconstructed. Model breakdowns
reflect available source data, rather than invented historical precision.

The app sends usage to no server of ours. Live CLI mode can contact provider
endpoints and pricing sources. Updates come through Sparkle from the signed
feed of this repository's GitHub releases (`macos` release, `appcast.xml`),
checked automatically unless turned off in Settings › Updates or in offline
mode. No macOS version is published yet. The test app (`./build.sh --test`) has
no feed and never updates itself.

## Release

`./build.sh --release` builds the app for Apple Silicon only, signed ad hoc:
AI Usage Radar has no Apple Developer ID, so it is not notarized, and its
updates are trusted through Sparkle's own signature.

To publish a version:

1. Raise `Config/version`: Sparkle offers an update only to a higher version.
2. Write its section in `CHANGELOG.md`, with an English and a French block.
3. Commit and push.
4. Run `apps/macos/release.sh --dry-run`, which builds the archive, the signed
   feed and the checksums in `dist` without publishing, then
   `apps/macos/release.sh`.

`release.sh` builds exactly the pushed commit. It needs `gh` signed in to GitHub
and the Sparkle private key in the login keychain (account
`dev.scarlabeboy.aiusageradar`, whose public key is `Config/sparkle-public-key`);
macOS asks for the keychain password when Sparkle's tools read it, unless
**Always Allow** was chosen. Keep a copy of this key elsewhere: without it, no
installed app can be updated. The script publishes the `macos-vX.Y.Z` release,
never GitHub's latest release, which the Windows app reads, then the archive and
the feed on the `macos` pre-release, where installed apps look for updates.

Sparkle is BSD licensed; its license ships in the application. AI Usage Radar is
MIT licensed, like Agent Burn it is based on. Provider logos belong to their
respective owners and identify supported integrations; no endorsement is implied.
