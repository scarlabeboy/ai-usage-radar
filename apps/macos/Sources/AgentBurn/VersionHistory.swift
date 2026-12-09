import SwiftUI

/// A titled group of a version's notes, such as "Nouveautés" and its items.
struct NotesSection: Equatable {
  var title: String?
  var items: [String]
}

/// One version of the CHANGELOG, as the version history shows it.
struct VersionNotes: Equatable {
  let version: String
  let sections: [NotesSection]
}

/// Every version of the CHANGELOG, newest first, in `lang`, as `changelogVersions` on Windows:
/// "## X.Y.Z" opens a version, its "#### English" or "#### Français" block is kept, "### " lines
/// are titles and "- " lines items; any other line becomes a plain item.
func changelogVersions(_ changelog: String, lang: Lang) -> [VersionNotes] {
  let blocks: [String: Lang] = ["english": .en, "français": .fr]
  var versions: [VersionNotes] = []
  var version: String?
  var block: Lang?
  var sections: [NotesSection] = []
  func close() {
    let kept = sections.filter { !$0.items.isEmpty }
    if let version, !kept.isEmpty {
      versions.append(VersionNotes(version: version, sections: kept))
    }
  }
  // "\r\n" is one Character in Swift: a CHANGELOG checked out on Windows would give one line.
  let text = changelog.replacingOccurrences(of: "\r\n", with: "\n")
  for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
    let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if line.hasPrefix("## ") {
      close()
      let name = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
      let parts = name.split(separator: ".", omittingEmptySubsequences: false)
      let valid =
        parts.count == 3
        && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
      version = valid ? name : nil
      block = nil
      sections = []
      continue
    }
    guard version != nil else { continue }
    if line.hasPrefix("#### ") {
      block = blocks[line.dropFirst(5).trimmingCharacters(in: .whitespaces).lowercased()]
      continue
    }
    if line.isEmpty || line.hasPrefix("<!--") || block != lang { continue }
    if line.hasPrefix("#") {
      let title = line.drop { $0 == "#" }
      if title.first == " " {
        sections.append(NotesSection(title: title.trimmingCharacters(in: .whitespaces), items: []))
        continue
      }
    }
    if sections.isEmpty { sections.append(NotesSection(title: nil, items: [])) }
    var item = Substring(line)
    if item.hasPrefix("- ") || item.hasPrefix("* ") { item = item.dropFirst(2) }
    sections[sections.count - 1].items.append(item.trimmingCharacters(in: .whitespaces))
  }
  close()
  return versions
}

/// What every version brought, newest first and in the interface language, from the CHANGELOG
/// built into the app, as the Windows card: readable offline. Only the installed version starts
/// open.
struct VersionHistory: View {
  private static let changelog = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md")
    .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
  private let installed =
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
  @State private var opened: Set<String>?

  var body: some View {
    let versions = changelogVersions(Self.changelog ?? "", lang: .current)
    if !versions.isEmpty {
      SettingsCard(
        id: "versions", title: tr("Version history", "Historique des versions"),
        icon: .symbol("info.circle")
      ) {
        SettingNote(
          tr(
            "What each version brought, newest first.",
            "Ce que chaque version a apporté, de la plus récente à la plus ancienne."))
        ForEach(versions, id: \.version) { notes in
          SettingBlock {
            DisclosureGroup(isExpanded: open(notes.version)) {
              self.notes(notes.sections)
            } label: {
              HStack(spacing: 8) {
                Text(tr("Version \(notes.version)", "Version \(notes.version)"))
                  .fontWeight(.medium)
                if notes.version == installed {
                  Text(tr("Installed", "Installée")).font(.caption).fontWeight(.medium)
                    .foregroundStyle(BurnTheme.radar)
                    .padding(.horizontal, 10).padding(.vertical, 1)
                    .background(BurnTheme.background, in: Capsule())
                    .overlay(Capsule().strokeBorder(BurnTheme.line))
                }
              }
            }
          }
        }
      }
    }
  }

  private func open(_ version: String) -> Binding<Bool> {
    Binding(
      get: { (opened ?? Set([installed].compactMap { $0 })).contains(version) },
      set: { isOpen in
        var next = opened ?? Set([installed].compactMap { $0 })
        if isOpen { next.insert(version) } else { next.remove(version) }
        opened = next
      })
  }

  /// In a box of the page's colour, its titles in the theme's, as `.notes` on Windows.
  private func notes(_ sections: [NotesSection]) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
        VStack(alignment: .leading, spacing: 4) {
          if let title = section.title {
            Text(title).font(.callout).fontWeight(.semibold).foregroundStyle(BurnTheme.radar)
          }
          ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
            HStack(alignment: .firstTextBaseline, spacing: 6) {
              Text("•")
              // Inline Markdown only (`code`, **bold**), as the notes are written.
              Text((try? AttributedString(markdown: item)) ?? AttributedString(item))
                .fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout)
          }
        }
      }
    }
    .padding(.horizontal, 14).padding(.vertical, 10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(BurnTheme.background, in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(BurnTheme.line))
    .padding(.top, 6)
  }
}
