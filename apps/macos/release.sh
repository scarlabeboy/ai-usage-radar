#!/bin/bash
# Build and publish exactly a pushed commit of AI Usage Radar for macOS: its version, notes and
# code all come from that commit, never from local files. `--dry-run` builds the archive, the
# signed feed and the checksums in apps/macos/dist without publishing anything, from the last
# commit, whether pushed or not.
set -euo pipefail
cd "$(dirname "$0")/../.."
root="$PWD"
dry_run=0
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != --dry-run ) ]]; then
  echo "Usage: apps/macos/release.sh [--dry-run]" >&2; exit 1
fi
[[ $# -eq 0 ]] || dry_run=1
repo="scarlabeboy/ai-usage-radar"
# Created by `generate_keys --account dev.scarlabeboy.aiusageradar`; its public key is
# Config/sparkle-public-key.
sparkle_account="dev.scarlabeboy.aiusageradar"
archive_name="AI-Usage-Radar-macOS.zip"
commit="$(git rev-parse HEAD)"
branch="$(git branch --show-current)"
# Sparkle's tools from this checkout, not the commit's copy: at a fixed place, an "Always Allow"
# given once to read the key in the Keychain holds from one release to the next.
artifacts="$root/apps/macos/.build/artifacts"
generator="$(find "$artifacts" -type f -name generate_appcast -print -quit 2>/dev/null || true)"
signer="$(find "$artifacts" -type f -name sign_update -not -path '*old_dsa*' -print -quit 2>/dev/null || true)"
if [[ -z "$generator" || -z "$signer" ]]; then echo "Build the app once (./build.sh) for Sparkle's tools." >&2; exit 1; fi
work="$(mktemp -d "${TMPDIR:-/tmp}/ai-usage-radar-release.XXXXXX")"
trap 'rm -rf "$work"' EXIT
git archive "$commit" | tar -x -C "$work"
version="$(tr -d '\n' < "$work/apps/macos/Config/version")"
tag="macos-v$version"
if [[ "$dry_run" == 0 ]]; then
  if [[ "$(git ls-remote origin "refs/heads/$branch" | cut -f1)" != "$commit" ]]; then
    echo "Push the release commit before publishing." >&2; exit 1
  fi
  if ! git diff --quiet HEAD -- apps/macos rust; then echo "Commit app and CLI changes first." >&2; exit 1; fi
  # GitHub keeps an existing tag where it is, whatever --target says.
  tagged="$(git ls-remote origin "refs/tags/$tag" "refs/tags/$tag^{}" | cut -f1 | tail -n 1)"
  if [[ -n "$tagged" && "$tagged" != "$commit" ]]; then echo "$tag already points to $tagged." >&2; exit 1; fi
  existing_draft="$(gh release view "$tag" --repo "$repo" --json isDraft --jq .isDraft 2>/dev/null || true)"
  if [[ "$existing_draft" == false ]]; then echo "$tag is already published" >&2; exit 1; fi
  channel="$(gh release view macos --repo "$repo" --json isDraft,isPrerelease \
    --jq '"\(.isDraft) \(.isPrerelease)"' 2>/dev/null || true)"
  if [[ -n "$channel" && "$channel" != "false true" ]]; then
    echo "The macos release must be a published pre-release." >&2; exit 1
  fi
fi
# The notes of this version, from its CHANGELOG.md section: the whole section for the GitHub
# release, its English and French blocks for the feed, where Sparkle shows the app's language.
python3 -I - "$work/apps/macos/CHANGELOG.md" "$version" "$work" <<'PY'
import pathlib, re, sys
changelog = pathlib.Path(sys.argv[1])
text = changelog.read_text() if changelog.exists() else ""
version, work = sys.argv[2], pathlib.Path(sys.argv[3])
match = re.search(rf"^## {re.escape(version)}\n(.*?)(?=^## |\Z)", text, re.M | re.S)
if not match:
    sys.exit(f"CHANGELOG.md has no section for {version}.")
section = match.group(1).strip()
blocks = re.split(r"^#### (English|Français)\n", section, flags=re.M)
notes = dict(zip(blocks[1::2], (block.strip() for block in blocks[2::2])))
if not notes.get("English") or not notes.get("Français"):
    sys.exit(f"The {version} section needs an English and a Français block.")
if any("]]>" in note for note in notes.values()):
    sys.exit("The notes cannot contain ]]>.")
(work / "notes.md").write_text(section + "\n")
(work / "en.md").write_text(notes["English"] + "\n")
(work / "fr.md").write_text(notes["Français"] + "\n")
PY
# The CLI embeds LiteLLM's prices, used offline and when their download fails, when it is built.
# By default build.rs takes the version locked in flake.lock, months old: as the Windows release,
# give it LiteLLM's current ones. When they cannot be fetched, or are not a table of at least 1000
# models, it keeps the locked version.
prices="$work/litellm-pricing.json"
unset AI_USAGE_RADAR_PRICING_JSON_PATH
if curl -fsSL --retry 3 --max-time 60 -o "$prices" \
  https://raw.githubusercontent.com/BerriAI/litellm/main/model_prices_and_context_window.json \
  && models="$(python3 -I -c 'import json, sys
table = json.load(open(sys.argv[1]))
print(len(table) if isinstance(table, dict) else 0)' "$prices")" \
  && ((models >= 1000)); then
  export AI_USAGE_RADAR_PRICING_JSON_PATH="$prices"
  echo "Embedding LiteLLM's current prices ($models models)."
else
  echo "Warning: LiteLLM prices not fetched or not usable; the CLI keeps the locked version." >&2
fi
cd "$work/apps/macos"
./build.sh --release
archive="$PWD/dist/$archive_name"
ditto -c -k --sequesterRsrc --keepParent 'dist/AI Usage Radar.app' "$archive"
mkdir dist/feed
cp "$archive" dist/feed/
# Signs the archive, and the feed, as the app requires a signed feed (SURequireSignedFeed).
"$generator" --account "$sparkle_account" \
  --download-url-prefix "https://github.com/$repo/releases/download/$tag/" \
  --link "https://github.com/$repo" dist/feed
# generate_appcast writes notes in one language only: the two blocks go in the item, then the
# feed is signed again so its signature covers them.
python3 -I - dist/feed/appcast.xml "$work/en.md" "$work/fr.md" <<'PY'
import pathlib, sys
feed = pathlib.Path(sys.argv[1])
text = feed.read_text()
if text.count("</item>") != 1:
    sys.exit("The feed should hold exactly one update.")
# generate_appcast only warns when the Keychain key is not the app's, and leaves the archive unsigned.
if "sparkle:edSignature=" not in text:
    sys.exit("The archive is not signed: is the Keychain key the one in Config/sparkle-public-key?")
notes = "".join(
    f'<description xml:lang="{lang}" sparkle:format="markdown"><![CDATA[\n'
    f"{pathlib.Path(path).read_text()}]]></description>\n"
    for lang, path in (("en", sys.argv[2]), ("fr", sys.argv[3])))
feed.write_text(text.replace("</item>", notes + "</item>"))
PY
"$signer" --account "$sparkle_account" dist/feed/appcast.xml
"$signer" --account "$sparkle_account" --verify dist/feed/appcast.xml
cp dist/feed/appcast.xml dist/appcast.xml
(cd dist && shasum -a 256 "$archive_name" > SHA256SUMS)
mkdir -p "$root/apps/macos/dist"
cp dist/{"$archive_name",appcast.xml,SHA256SUMS} "$root/apps/macos/dist/"
if [[ "$dry_run" == 1 ]]; then
  echo "Dry run: $tag built in $root/apps/macos/dist, nothing published."
  exit 0
fi
# Never "latest": the Windows app takes its updates from the latest release.
if [[ "$existing_draft" == true ]]; then
  gh release upload "$tag" "dist/$archive_name" dist/appcast.xml dist/SHA256SUMS --repo "$repo" --clobber
  gh release edit "$tag" --repo "$repo" --target "$commit" --notes-file "$work/notes.md" --draft=false --latest=false
else
  gh release create "$tag" "dist/$archive_name" dist/appcast.xml dist/SHA256SUMS --repo "$repo" \
    --target "$commit" --title "AI Usage Radar for macOS $version" --notes-file "$work/notes.md" --latest=false
fi
# From here $tag is published and a rerun stops at it: if the update channel is not finished,
# say how to finish it by hand from the copies in apps/macos/dist.
channel_notes='Current Mac download and signed update feed. Versioned archives are in the macos-v* releases.'
finish_by_hand() {
  local files="$root/apps/macos/dist"
  {
    echo "$tag is published, but the macos update channel is not up to date."
    echo "First check that GitHub's latest release is still a Windows one:"
    printf 'gh release view --repo %s --json tagName --jq .tagName\n' "$repo"
    echo "Then finish the channel with:"
    if [[ -z "$channel" ]]; then
      printf 'gh release create macos --repo %s --target %s --title %q --notes %q --prerelease --latest=false\n' \
        "$repo" "$commit" 'macOS update channel' "$channel_notes"
    fi
    printf 'gh release upload macos %q %q --repo %s --clobber\n' "$files/$archive_name" "$files/SHA256SUMS" "$repo"
    printf 'gh release upload macos %q --repo %s --clobber\n' "$files/appcast.xml" "$repo"
  } >&2
}
trap finish_by_hand ERR
latest="$(gh api "repos/$repo/releases/latest" --jq .tag_name)"
if [[ "$latest" == macos* ]]; then
  echo "GitHub made $latest its latest release, which the Windows app reads. Mark the Windows release latest again (gh release edit <tag> --latest) first." >&2
  finish_by_hand
  exit 1
fi
# The update channel, last: installed apps see the version only once its feed is here. Its
# enclosure points to the versioned archive above.
if [[ -z "$channel" ]]; then
  gh release create macos --repo "$repo" --target "$commit" --title 'macOS update channel' \
    --notes "$channel_notes" --prerelease --latest=false
  channel="false true"
fi
gh release upload macos "dist/$archive_name" dist/SHA256SUMS --repo "$repo" --clobber
# The feed alone and last: replacing it removes the old one first.
gh release upload macos dist/appcast.xml --repo "$repo" --clobber
trap - ERR
echo "Published $tag."
