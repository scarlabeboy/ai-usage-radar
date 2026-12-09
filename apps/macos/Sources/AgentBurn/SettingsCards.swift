import SwiftUI

/// A tab of Settings, as `.set-page` on Windows: its cards one under the other, scrolled.
struct SettingsPage<Content: View>: View {
  @ViewBuilder let content: Content
  var body: some View {
    ScrollView {
      VStack(spacing: 12) { content }
        .padding(16)
        .frame(maxWidth: .infinity)
    }
  }
}

/// The icon of a settings card: an SF Symbol, or one of the app's glyphs.
enum SettingsIcon {
  case symbol(String)
  case glyph(String)
}

/// A settings section, as `SettingsCard` on Windows: its whole title line folds or opens it;
/// every section starts open, and the ones the user folds stay folded at the next launch (`id`
/// names it in that memory).
struct SettingsCard<Content: View>: View {
  let id: String
  let title: String
  let icon: SettingsIcon
  @ViewBuilder let content: Content
  /// The folded cards' ids, comma-separated.
  @AppStorage("foldedSettings") private var foldedIds = ""

  private var folded: Bool { foldedIds.split(separator: ",").contains { $0 == id } }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Button(action: toggle) {
        HStack(spacing: 9) {
          Group {
            switch icon {
            case .symbol(let name): Image(systemName: name).font(.system(size: 13))
            case .glyph(let name): GlyphImage(name: name)
            }
          }
          .frame(width: 16, height: 16)
          Text(title).font(.system(size: 14, weight: .semibold))
          Spacer(minLength: 8)
          Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .rotationEffect(.degrees(folded ? -90 : 0))
        }
        .padding(.top, 12).padding(.bottom, folded ? 12 : 8)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(title)
      .accessibilityValue(folded ? tr("Folded", "Replié") : tr("Open", "Déplié"))
      if !folded { content }
    }
    .padding(.horizontal, 16).padding(.bottom, folded ? 0 : 4)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(BurnTheme.card, in: RoundedRectangle(cornerRadius: 12))
    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(BurnTheme.cardStroke))
  }

  private func toggle() {
    var ids = foldedIds.split(separator: ",").map(String.init).filter { $0 != id }
    if !folded { ids.append(id) }
    foldedIds = ids.joined(separator: ",")
  }
}

/// One setting, as `SettingRow` on Windows: its name and a short description on the left, its
/// control on the right, under a line.
struct SettingRow<Control: View>: View {
  let title: String
  var description: String?
  @ViewBuilder let control: Control

  init(_ title: String, _ description: String? = nil, @ViewBuilder control: () -> Control) {
    self.title = title
    self.description = description
    self.control = control()
  }

  var body: some View {
    VStack(spacing: 0) {
      SettingLine()
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 2) {
          Text(title).fontWeight(.medium)
          if let description, !description.isEmpty {
            Text(description).font(.caption).foregroundStyle(.secondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        control
      }
      .padding(.vertical, 10)
    }
  }
}

/// A row of its own under a line: a list, a message or the card's closing note.
struct SettingBlock<Content: View>: View {
  @ViewBuilder let content: Content
  var body: some View {
    VStack(spacing: 0) {
      SettingLine()
      VStack(alignment: .leading, spacing: 8) { content }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
    }
  }
}

/// The closing note of a card, in small grey text.
struct SettingNote: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    SettingBlock {
      Text(text).font(.caption).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

/// A message under a setting: an error in red, or a step to take.
struct SettingMessage: View {
  let text: String
  var error = false
  var body: some View {
    Text(text).font(.caption).foregroundStyle(error ? Color.red : Color.secondary)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.bottom, 10)
  }
}

/// The line between two rows of a card.
struct SettingLine: View {
  var body: some View {
    Rectangle().fill(BurnTheme.cardStroke).frame(height: 1)
  }
}

/// A switch with its name hidden: the row shows it.
struct SettingSwitch: View {
  let label: String
  @Binding var isOn: Bool
  init(_ label: String, isOn: Binding<Bool>) {
    self.label = label
    self._isOn = isOn
  }
  var body: some View {
    Toggle(label, isOn: $isOn).labelsHidden().toggleStyle(.switch)
  }
}
