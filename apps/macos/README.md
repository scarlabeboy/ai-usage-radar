# AI Usage Radar for macOS

Native SwiftUI dashboard and menu-bar app, backed by the Rust `ai-usage-radar-cli`.
macOS 14 or newer, Apple Silicon. It started as the macOS app of Melvynx's Agent Burn (MIT),
adapted to AI Usage Radar.

The Codex and Claude menu-bar tabs focus on remaining quota, its reset time, and
a compact usage forecast. Expand **Usage details** for spend, plan pricing, and
top models. Saved readings and update failures remain visible beside the quota.

## Install

Download `AI-Usage-Radar-macOS.zip` from the
[macOS release](https://github.com/scarlabeboy/ai-usage-radar/releases/tag/macos)
(each version also has its own `macos-v…` release), unzip it and move
`AI Usage Radar.app` to Applications. As it is not notarized, macOS blocks its first launch:
click **Done** in its dialog, open **System Settings › Privacy & Security**, click **Open
Anyway** and confirm, then open the app again (step by step in the
[main README](../../README.md#macos-1)). Later versions install themselves through
the app's updates. You can also build the app from source (below) and move
`dist/AI Usage Radar.app` to Applications; no Node.js installation is needed. Enable **Settings → General → Launch at login** to start automatically
when you sign in. Registration uses macOS Login Items; any required approval is
shown in Settings. Disable the option to remove the login item. Menu-bar-only mode
is respected at startup.

Use Settings to configure sources. The menu-bar percentage can show Codex, Claude, or Cursor remaining
quota; change it from the percentage menu or **Settings → General → Menu bar icon**. Enable **Settings → General → Menu bar only** to hide the app from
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

Xcode 26 or newer and Rust are required; the Rust version is pinned by
`rust-toolchain.toml` at the repository root. `just build` and `just test` run the
same commands. Swift dependencies are pinned in Package.resolved. The default build
is ad-hoc signed for local development.

To try a change without touching an installed copy, build the test app. It has its
own bundle identifier (`dev.scarlabeboy.aiusageradar.test`), settings, data folder
(`~/Library/Application Support/AI Usage Radar Test`), CLI cache and background
agent:

```sh
./build.sh --test
open 'dist/AI Usage Radar Test.app'
```

## Data

Period changes immediately filter saved daily totals. Missing model detail loads
in the background without disabling the selector. Recent reports are reused, and
rapid changes load the latest selected period. Harness tabs read only their own
source; General reads all sources. Automatic refresh maintains history and recovery
files without dashboard controls. If a refresh fails, saved data stays visible.

**Refresh** (⌘R, footer and toolbar) reloads reports and live quotas. **Refresh
Quotas Only** (⇧⌘R, Usage menu) is a hard refresh of the quotas: it waits for any running collection, bypasses shared
readings, and retries every fallback. By default the app does not renew Claude
Code's sign-in: it runs the CLI with `AI_USAGE_RADAR_NO_RENEW=1`, as the Windows
app does, because a renewal can sign out a running `claude` command. When the
sign-in has expired, run `claude` and `/login`. **Settings → Accounts → Renew the
Claude Code sign-in** lets the app and its background agent renew it, which keeps
the Claude quota readable if you only use the Claude apps.

Turned on in **Settings → General → Collect quotas every minute** (off by
default), a macOS background agent collects Codex, Claude, and Cursor
promotional-credit quotas every minute, even after the app quits; allow
background activity in macOS Settings if requested. Turn it off to remove it. The agent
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
`daily-metrics.json`, in the Windows app's format, keeps days providers stop
returning; an older `metrics-history.json` is read once, while it does not exist yet. Days still present
in an all-time snapshot follow that latest report, so a stale `today` or
`month` cache cannot double the same day's spend. Filtered period snapshots
only fill missing dates. There is no expiration. Its `.bak` is the previous valid copy. No prompts or
conversations are archived. Back up this directory to protect against disk loss.
Old data absent from every source cannot be reconstructed. Model breakdowns
reflect available source data, rather than invented historical precision.

The app sends usage to no server of ours. Live CLI mode can contact provider
endpoints and pricing sources. Reading the Claude quota reads Claude Code's
sign-in from the login keychain (item `Claude Code-credentials`), so macOS may ask
to allow it. Updates come through Sparkle from the signed
feed of this repository's GitHub releases (`macos` release, `appcast.xml`),
checked automatically unless turned off in Settings › Updates or in offline
mode. The test app (`./build.sh --test`) has
no feed and never updates itself.

## Release

`./build.sh --release` builds the app for Apple Silicon only, signed ad hoc:
AI Usage Radar has no Apple Developer ID, so it is not notarized, and its
updates are trusted through Sparkle's own signature.

To publish a version:

1. Raise `Config/version`: Sparkle offers an update only to a higher version.
2. Write its section in `CHANGELOG.md`, with an English and a French block.
3. Commit and push.
4. Run the "macOS release" workflow (Actions › macOS release › Run workflow, or
   `gh workflow run macos-release.yaml`). On a GitHub Apple Silicon runner
   (`xcode-27`), it runs the tests, builds the pushed commit with LiteLLM's prices
   of the day embedded in the CLI for offline mode, as the Windows release does
   (the version locked in `flake.lock` if they cannot be fetched or look wrong),
   signs the archive and the feed, and drafts the `macos-vX.Y.Z` release with the
   archive, `appcast.xml` and `SHA256SUMS`.
5. Review the draft, then publish it. It is a pre-release, so GitHub never makes
   it the latest release, which the Windows app reads. Publishing starts the
   "macOS update channel" workflow, which checks the files and puts the archive
   and the feed on the `macos` pre-release, where installed apps look for
   updates: they see the version only then.

The Sparkle private key is the repository secret `SPARKLE_PRIVATE_KEY`, exported
once from the login keychain (`generate_keys --account dev.scarlabeboy.aiusageradar
-x <file>`; its public key is `Config/sparkle-public-key`); the workflow passes it
to Sparkle's tools through standard input only. Keep a copy of this key
elsewhere: without it, no installed app can be updated. `release.sh.bak`, the
former local release script, is kept for now as a fallback.

Sparkle is BSD licensed; its license ships in the application. AI Usage Radar is
MIT licensed, like Agent Burn it is based on. Provider logos belong to their
respective owners and identify supported integrations; no endorsement is implied.
