import Foundation
import Testing

@testable import AgentBurn

/// The CHANGELOG gives one entry per version, newest first, with the block of the language
/// asked for; a heading that is not a version, and a version with nothing in that language, are
/// left out.
@Test func theVersionHistoryReadsTheChangelog() {
  let changelog = """
    # Changelog

    Intro text.

    ## 0.10.0

    #### English

    ### New
    - A `new` thing.
    Plain line.

    #### Français

    ### Nouveautés
    - Une nouveauté.

    ## Unreleased

    #### English
    - Not a version.

    ## 0.9.0

    #### Français

    - Seulement en français.
    """
  #expect(
    changelogVersions(changelog, lang: .en) == [
      VersionNotes(
        version: "0.10.0",
        sections: [NotesSection(title: "New", items: ["A `new` thing.", "Plain line."])])
    ])
  #expect(
    changelogVersions(changelog, lang: .fr) == [
      VersionNotes(
        version: "0.10.0", sections: [NotesSection(title: "Nouveautés", items: ["Une nouveauté."])]),
      VersionNotes(
        version: "0.9.0", sections: [NotesSection(title: nil, items: ["Seulement en français."])]),
    ])
}

/// The app's own CHANGELOG has the notes of its version in both languages.
@Test func theChangelogHasThisVersion() throws {
  let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("../../CHANGELOG.md")
  let changelog = try String(contentsOf: url, encoding: .utf8)
  let version = try String(
    contentsOf: url.deletingLastPathComponent().appendingPathComponent("Config/version"),
    encoding: .utf8
  ).trimmingCharacters(in: .whitespacesAndNewlines)
  #expect(changelogVersions(changelog, lang: .en).first?.version == version)
  #expect(changelogVersions(changelog, lang: .fr).first?.version == version)
}

/// The installed version's line, as `checkHint` on Windows.
@Test func theUpdateLineSaysTheLastAndNextCheck() {
  let now = Date(timeIntervalSince1970: 1_796_000_000)
  let last = now.addingTimeInterval(-60)
  let next = now.addingTimeInterval(3600)
  let at = updateCheckTime(last, now: now)
  let around = next.formatted(.app(date: .omitted, time: .shortened))
  #expect(
    updateCheckText(checking: true, error: "x", upToDate: true, last: last, next: next, now: now)
      == tr("Checking…", "Recherche en cours…"))
  #expect(
    updateCheckText(checking: false, error: "offline", upToDate: true, last: last, next: nil)
      == tr("Check failed: offline", "Recherche impossible : offline"))
  #expect(
    updateCheckText(checking: false, error: nil, upToDate: false, last: nil, next: next, now: now)
      == tr("Not checked yet", "Pas encore vérifié")
      + tr(" · next check around \(around)", " · prochaine vérification vers \(around)"))
  #expect(
    updateCheckText(checking: false, error: nil, upToDate: true, last: last, next: nil, now: now)
      == tr("Up to date · checked \(at)", "À jour · vérifié \(at)"))
  #expect(
    updateCheckText(checking: false, error: nil, upToDate: false, last: last, next: nil, now: now)
      == tr("Checked \(at)", "Vérifié \(at)"))
  // Another day gives its date too.
  #expect(updateCheckTime(now.addingTimeInterval(-3 * 86400), now: now).count > at.count)
}

/// A CHANGELOG with Windows line ends reads the same.
@Test func theVersionHistoryReadsWindowsLineEnds() {
  let changelog = "## 0.9.0\r\n\r\n#### English\r\n\r\n### New\r\n- One.\r\n"
  #expect(
    changelogVersions(changelog, lang: .en) == [
      VersionNotes(version: "0.9.0", sections: [NotesSection(title: "New", items: ["One."])])
    ])
}

/// The automatic checks switch keeps the choice made in 0.9.0, when Sparkle held it.
@Test func automaticChecksKeepTheEarlierChoice() {
  #expect(automaticChecksOn(saved: nil, sparkle: nil))
  #expect(!automaticChecksOn(saved: nil, sparkle: false))
  #expect(automaticChecksOn(saved: true, sparkle: false))
  #expect(!automaticChecksOn(saved: false, sparkle: true))
}
