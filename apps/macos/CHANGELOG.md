# Changelog

Each version's section becomes the notes of its GitHub release (`macos-v…`) and of the update
feed, which the app shows before installing an update (`release.sh`, which stops when the version
has no section). A section starts with `## X.Y.Z`, the version in `Config/version`, and holds one
`#### English` block (New, Improvements, Fixes, Removed) and one `#### Français` block
(Nouveautés, Améliorations, Corrections, Retiré), written in Markdown, with no `## ` line and no
`]]>` inside; the app shows the block of its language. The history before the first version is in `CHANGELOG-PRERELEASE.md`.
