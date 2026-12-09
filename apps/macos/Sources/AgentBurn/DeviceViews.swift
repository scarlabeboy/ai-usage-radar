import AppKit
import SwiftUI

/// A Windows glyph drawn in the text colour.
struct GlyphImage: View {
  let name: String
  var size: CGFloat = 16
  var body: some View {
    if let image = TitleGlyphs.images[name] {
      Image(nsImage: image).renderingMode(.template).resizable().frame(width: size, height: size)
    }
  }
}

/// The device being added (no `id`) or changed; its kind is set once, when it is added.
private struct DeviceDraft: Equatable {
  var id: String?
  var kind: DeviceKind
  var name: String
  var folder: String
}

/// Other devices (Settings › Devices), as `DeviceSettings.tsx` on Windows: this
/// Mac's name, then the other computers, each with its kind, name and the folder where the user
/// puts its copies. A folder that is not one of that kind is refused with a message.
struct DeviceSettings: View {
  @Environment(UsageStore.self) private var store
  @State private var ownName = ""
  /// This Mac's saved name when the page opened, kept when a typed name is refused.
  @State private var nameBefore: String?
  // Messages are kept as what writes them, so they follow a change of language.
  @State private var ownProblem: (() -> String)?
  @State private var draft: DeviceDraft?
  @State private var problem: (() -> String)?
  /// The folder check under way, numbered: Cancel drops it, and one that ends late is not used.
  @State private var checking: Int?
  @State private var checks = 0

  var body: some View {
    SettingsCard(
      id: "devices", title: tr("Other devices", "Autres appareils"), icon: .glyph("monitor")
    ) {
      SettingRow(
        tr("Name of this Mac", "Nom de ce Mac"),
        tr(
          "Shown in the side bar. Left empty, it keeps the default name.",
          "Affiché dans la barre latérale. Laissé vide, il garde le nom par défaut.")
      ) {
        // A framed field, as on Windows: the default name shows in it until another is typed.
        // Saved as it is typed: a Settings window gives no reliable end of editing to wait for.
        TextField(
          tr("Name of this Mac", "Nom de ce Mac"), text: $ownName, prompt: Text(defaultDeviceName)
        )
        .labelsHidden().textFieldStyle(.roundedBorder).frame(width: 180)
        .onChange(of: ownName) { saveOwnName() }
      }
      if let ownProblem { SettingMessage(text: ownProblem(), error: true) }
      SettingRow(
        tr("Devices", "Appareils"),
        tr(
          "Other computers whose usage you copy into a folder, with the tool of your choice.",
          "D'autres ordinateurs dont vous copiez l'usage dans un dossier, avec l'outil de votre choix."
        )
      ) {
        if store.devices.count < maxDevices {
          Button(tr("Add a device…", "Ajouter un appareil…")) {
            start(DeviceDraft(kind: .windows, name: "", folder: ""))
          }
          .disabled(draft != nil)
        }
      }
      ForEach(store.devices) { device in
        HStack(spacing: 8) {
          GlyphImage(name: device.kind.glyph).foregroundStyle(.secondary)
          Text(device.name)
          Text(device.kind.short + " · " + device.folder)
            .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            .help(device.folder)
          Spacer()
          Button {
            start(
              DeviceDraft(
                id: device.id, kind: device.kind, name: device.name, folder: device.folder))
          } label: {
            Image(systemName: "pencil")
          }
          .buttonStyle(.borderless).disabled(draft != nil)
          .accessibilityLabel(edit(device)).help(edit(device))
          Button {
            store.devices.removeAll { $0.id == device.id }
          } label: {
            Image(systemName: "minus.circle")
          }
          .buttonStyle(.borderless).disabled(draft != nil)
          .accessibilityLabel(remove(device)).help(remove(device))
        }
        .padding(.bottom, 8)
      }
      if let current = draft { form(current) }
      SettingNote(
        tr(
          "Only the usage and costs of these devices are read, never their quotas. The copies are read again at each refresh, in offline mode too; the date of the latest shows on the device.",
          "Seuls l'usage et les coûts de ces appareils sont lus, jamais leurs quotas. Les copies sont relues à chaque actualisation, aussi en mode hors ligne ; la date de la dernière s'affiche sur l'appareil."
        ))
    }
    .onAppear {
      nameBefore = store.thisDeviceName
      ownName = store.thisDeviceName ?? ""
    }
  }

  private func edit(_ device: Device) -> String {
    tr("Edit \(device.name)", "Modifier \(device.name)")
  }

  private func remove(_ device: Device) -> String {
    tr("Remove \(device.name)", "Retirer \(device.name)")
  }

  /// The device form, in rows as `.device-form` on Windows.
  @ViewBuilder private func form(_ current: DeviceDraft) -> some View {
    SettingRow("Type") {
      Picker(
        "Type",
        selection: Binding(
          get: { current.kind },
          set: { kind in
            start(
              DeviceDraft(id: current.id, kind: kind, name: current.name, folder: current.folder))
          })
      ) {
        ForEach(DeviceKind.allCases) { Text($0.label).tag($0) }
      }
      .labelsHidden().fixedSize()
      .disabled(current.id != nil)
    }
    SettingRow(tr("Name", "Nom")) {
      TextField(
        tr("Name", "Nom"),
        text: Binding(
          get: { draft?.name ?? "" },
          set: { name in
            draft?.name = name
            problem = nil
            // The check under way was of what was filled in before.
            checking = nil
          }),
        prompt: Text(current.kind.placeholder)
      )
      .labelsHidden().textFieldStyle(.roundedBorder).frame(width: 180)
    }
    SettingRow(tr("Folder", "Dossier"), current.kind.help) {
      Button(tr("Browse…", "Parcourir…"), action: browse)
    }
    if !current.folder.isEmpty {
      Text(current.folder).font(.system(.caption, design: .monospaced)).lineLimit(1)
        .truncationMode(.middle).help(current.folder)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 8)
    }
    if let problem { SettingMessage(text: problem(), error: true) }
    HStack {
      Spacer()
      Button(tr("Cancel", "Annuler")) {
        draft = nil
        problem = nil
        checking = nil
      }
      Button(
        current.id == nil ? tr("Add", "Ajouter") : tr("Save", "Enregistrer"), action: submit
      )
      .buttonStyle(.borderedProminent).disabled(checking != nil)
    }
    .padding(.bottom, 10)
  }

  /// Empty gives the default name back; a name another device has is refused.
  private func saveOwnName() {
    let saved = ownDeviceName(
      ownName, before: nameBefore, saved: store.thisDeviceName, devices: store.devices)
    ownProblem = saved.problem.map { refused in { refused.text } }
    store.thisDeviceName = saved.name
  }

  /// Any change to the form clears the last message, which no longer matches what is filled in.
  private func start(_ next: DeviceDraft) {
    draft = next
    problem = nil
    checking = nil
  }

  private func browse() {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.message = tr("Folder of this device's copies", "Dossier des copies de cet appareil")
    guard panel.runModal() == .OK, let path = panel.url?.standardizedFileURL.path else { return }
    draft?.folder = path
    problem = nil
    checking = nil
  }

  /// What refuses the name or the folder before the folder itself is checked.
  private func refusal(_ submitted: DeviceDraft) -> (() -> String)? {
    if let refused = deviceNameProblem(
      submitted.name, devices: store.devices, thisName: store.thisName, except: submitted.id)
    {
      return { refused.text }
    }
    if submitted.folder.trimmingCharacters(in: .whitespaces).isEmpty {
      return { tr("Choose the folder of its copies.", "Choisissez le dossier de ses copies.") }
    }
    if deviceFolderTaken(submitted.folder, devices: store.devices, except: submitted.id) {
      return {
        tr(
          "This folder is already another device's.",
          "Ce dossier est déjà celui d'un autre appareil.")
      }
    }
    return nil
  }

  private func submit() {
    guard let submitted = draft, checking == nil else { return }
    if let refused = refusal(submitted) {
      problem = refused
      return
    }
    checks += 1
    let check = checks
    checking = check
    let own = store.dataDirectory
    Task {
      // Off the main thread: a folder on a share that does not answer must not freeze the window.
      let refused = await Task.detached(priority: .userInitiated) { () -> DeviceError? in
        do {
          try checkDeviceFolder(kind: submitted.kind, folder: submitted.folder, own: own)
          return nil
        } catch {
          return error as? DeviceError ?? .unreadable
        }
      }.value
      // The form as it is now: a check that ends after Cancel or a change is not used.
      guard checking == check else { return }
      checking = nil
      guard draft == submitted else { return }
      // The devices may have changed while the folder was checked.
      if let refused = refused.map({ error in { error.refusal(submitted.kind) } })
        ?? refusal(submitted)
      {
        problem = refused
        return
      }
      let saved = Device(
        id: submitted.id ?? newDeviceId(store.devices), kind: submitted.kind,
        name: cleanDeviceName(submitted.name), folder: submitted.folder)
      if submitted.id != nil {
        store.devices = store.devices.map { $0.id == saved.id ? saved : $0 }
      } else {
        store.devices.append(saved)
      }
      draft = nil
    }
  }
}

/// The logo of a WSL distribution from its name, with its brand color, as `distroLogoId` on
/// Windows; Tux, in the text color, for a distribution without one.
private func distroLogo(_ name: String) -> (glyph: String, color: Color?) {
  func rgb(_ hex: Int) -> Color {
    Color(
      red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255,
      blue: Double(hex & 0xff) / 255)
  }
  let lower = name.lowercased()
  if lower.contains("ubuntu") { return ("distro-ubuntu", rgb(0xE95420)) }
  if lower.contains("debian") { return ("distro-debian", rgb(0xCE0056)) }
  if lower.contains("kali") { return ("distro-kali", rgb(0x557C94)) }
  // openSUSE only: SUSE Linux Enterprise has a logo of its own.
  if lower.contains("opensuse") { return ("distro-opensuse", rgb(0x73BA25)) }
  if lower.hasPrefix("arch") { return ("distro-arch", rgb(0x1793D1)) }
  return ("distro-tux", nil)
}

/// The devices of the side bar, as on Windows: every device, the other devices in a card of
/// their own (each apart, with its two parts while it is chosen), then this Mac in a frame tinted
/// with the accent. A card that holds the choice is outlined in the accent; the line chosen is
/// filled with it.
struct SidebarDevices: View {
  @Environment(UsageStore.self) private var store
  @AppStorage("sidebarDevicesFolded") private var folded = false

  var body: some View {
    let choice = store.deviceChoice
    Section(tr("Devices", "Appareils")) {
      // The cards as wide as the pill of a chosen page, their icons in the column of the pages'.
      Group {
        allCard(chosen: choice == .all)
        othersCard(choice)
        currentFrame(choice)
      }
      .listRowInsets(EdgeInsets(top: 3, leading: 0, bottom: 3, trailing: 0))
      // A sidebar row keeps 16 pt on each side even without insets.
      .padding(.horizontal, cardInset - 16)
    }
  }

  /// The room between a card and the side of the list: the inset of a chosen page's pill
  /// (`pagePill`).
  private let cardInset: CGFloat = 10

  private var allSpend: Double {
    (store.ownSidebarSpend ?? 0) + store.devices.reduce(0) { $0 + store.deviceSpend($1.id) }
  }

  /// Every device together, the total, in a card of its own like the others (`.nav-card.total`
  /// on Windows): a firmer outline, its name and icon in the accent.
  private func allCard(chosen: Bool) -> some View {
    row(
      title: tr("All devices", "Tous les appareils"), glyph: "devices", spend: allSpend,
      chosen: chosen, tint: BurnTheme.radar
    ) {
      store.storedDeviceChoice = .all
    }
    .padding(4)
    .background(BurnTheme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(chosen ? BurnTheme.radar : Color.primary.opacity(0.18)))
  }

  private func othersCard(_ choice: DeviceChoice) -> some View {
    let holds: Bool
    switch choice {
    case .others, .device: holds = true
    default: holds = false
    }
    return VStack(alignment: .leading, spacing: 2) {
      othersHeader(chosen: choice == .others)
      // Each device apart, under a rule, with its two parts when it is chosen.
      if !folded {
        VStack(alignment: .leading, spacing: 4) {
          ForEach(Array(store.devices.enumerated()), id: \.element.id) { index, device in
            if index > 0 { Divider() }
            deviceItem(device, choice: choice)
          }
        }
        .padding(.top, 4)
        .overlay(alignment: .top) { Divider() }
      }
    }
    .padding(4)
    .background(BurnTheme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(holds ? BurnTheme.radar : BurnTheme.cardStroke))
  }

  /// "Other devices", how many there are under it, and the chevron that folds them.
  private func othersHeader(chosen: Bool) -> some View {
    HStack(alignment: .top, spacing: 9) {
      Button {
        folded.toggle()
        // A device chosen in the list would be hidden: the other devices together are chosen.
        if folded, case .device = store.deviceChoice { store.storedDeviceChoice = .others }
      } label: {
        Image(systemName: "chevron.down")
          .font(.system(size: 10, weight: .bold))
          .rotationEffect(.degrees(folded ? -90 : 0))
          // The size of the icons around it, in their column.
          .frame(width: 18, height: 18)
          .foregroundStyle(chosen ? BurnTheme.onAccent : BurnTheme.radar)
          .background(
            chosen ? Color.black.opacity(0.22) : BurnTheme.radar.opacity(0.18),
            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
          )
          .frame(width: 20)
      }
      .buttonStyle(.plain)
      .help(foldText(folded))
      .accessibilityLabel(foldText(folded))
      Button {
        store.storedDeviceChoice = .others
      } label: {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          VStack(alignment: .leading, spacing: 1) {
            Text(tr("Other devices", "Autres appareils")).lineLimit(1)
            HStack(spacing: 5) {
              Text(
                store.devices.count == 1
                  ? tr("1 device", "1 appareil")
                  : tr("\(store.devices.count) devices", "\(store.devices.count) appareils")
              )
              .font(.system(size: 10))
              .foregroundStyle(chosen ? BurnTheme.onAccent.opacity(0.85) : .secondary)
              // Folded, the card says that one of its devices needs a look.
              if folded, let flag = firstIssue { clockFlag(flag) }
            }
          }
          // The room up to the spend, without a spacer and its two extra gaps.
          .frame(maxWidth: .infinity, alignment: .leading)
          spendText(store.devices.reduce(0) { $0 + store.deviceSpend($1.id) }, chosen: chosen)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(chosen ? .isSelected : [])
    }
    .padding(.vertical, 4).padding(.horizontal, 2)
    .foregroundStyle(chosen ? BurnTheme.onAccent : .primary)
    .background(
      chosen ? BurnTheme.radar : Color.clear,
      in: RoundedRectangle(cornerRadius: 8, style: .continuous))
  }

  private func deviceItem(_ device: Device, choice: DeviceChoice) -> some View {
    let here: DevicePart?? = {
      if case .device(let id, let part) = choice, id == device.id { return part }
      return nil
    }()
    return VStack(alignment: .leading, spacing: 2) {
      row(
        title: device.name, glyph: device.kind.glyph, flag: issue(device.id),
        spend: store.deviceSpend(device.id), chosen: here == .some(nil)
      ) { store.storedDeviceChoice = .device(device.id, part: nil) }
      // Its two parts only while it is chosen: the list stays short.
      if here != nil, let distro = wslName(device.id) {
        HStack(spacing: 4) {
          partButton(
            device.id, part: .windows, logo: ("windows", nil), chosen: here == .some(.windows))
          partButton(device.id, part: .wsl, logo: distroLogo(distro), chosen: here == .some(.wsl))
        }
      }
    }
  }

  /// This Mac, the device in use: tinted with the accent, titled in it, its name bolder.
  private func currentFrame(_ choice: DeviceChoice) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(tr("Current device", "Appareil actuel")).textCase(.uppercase)
        .font(.system(size: 10, weight: .semibold)).tracking(0.6)
        .foregroundStyle(BurnTheme.frameTitle)
        .padding(.horizontal, 2).padding(.top, 4).padding(.bottom, 2)
      row(
        // A Mac's icon, as the Mac devices of the Windows app.
        title: store.thisName, glyph: "laptop", bold: true, spend: store.ownSidebarSpend,
        chosen: choice == .this
      ) { store.storedDeviceChoice = .this }
    }
    .padding(4)
    .background(
      BurnTheme.radar.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(choice == .this ? BurnTheme.radar : BurnTheme.radar.opacity(0.45)))
  }

  private var firstIssue: String? {
    store.devices.lazy.compactMap { device in
      copyIssue(store.deviceCopies[device.id], now: store.quotaCheckDate).map {
        copyIssueText(name: device.name, issue: $0)
      }
    }.first
  }

  private func issue(_ id: String) -> String? {
    guard let device = store.devices.first(where: { $0.id == id }),
      let issue = copyIssue(store.deviceCopies[id], now: store.quotaCheckDate)
    else { return nil }
    return copyIssueText(name: device.name, issue: issue)
  }

  /// The WSL distribution of a device, for the logo of its WSL part; nil without one.
  private func wslName(_ id: String) -> String? {
    (store.deviceSources[id] ?? []).first { DevicePart.wsl.contains($0.own) }
      .map { String($0.own.dropFirst(4)) }
  }

  private func clockFlag(_ text: String) -> some View {
    GlyphImage(name: "clock", size: 13).foregroundStyle(BurnTheme.warn)
      .help(text).accessibilityLabel(text)
  }

  private func spendText(_ value: Double?, chosen: Bool) -> some View {
    Text(value.map(currency) ?? "").font(.system(size: 11)).monospacedDigit()
      .foregroundStyle(chosen ? BurnTheme.onAccent : .secondary).fixedSize()
  }

  /// Windows or WSL, side by side, each on its own ground; a logo in its color turns white with
  /// the text on the accent.
  private func partButton(
    _ id: String, part: DevicePart, logo: (glyph: String, color: Color?), chosen: Bool
  ) -> some View {
    Button {
      store.storedDeviceChoice = .device(id, part: part)
    } label: {
      HStack(spacing: 6) {
        GlyphImage(name: logo.glyph, size: 14)
          .foregroundStyle(chosen ? BurnTheme.onAccent : logo.color ?? .secondary)
        Text(part.label).font(.system(size: 11, weight: chosen ? .semibold : .regular))
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 5)
      .foregroundStyle(chosen ? BurnTheme.onAccent : .primary)
      .background(
        chosen ? BurnTheme.radar : BurnTheme.hover,
        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }

  /// A line of the menu; every icon in the same column. `tint` colours the name and icon while
  /// the line is not chosen.
  private func row(
    title: String, glyph: String, bold: Bool = false, flag: String? = nil, spend: Double?,
    chosen: Bool, tint: Color? = nil, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      // The icon in a 20 pt column 9 pt from the name, as the pages' icons below.
      HStack(spacing: 9) {
        GlyphImage(name: glyph, size: 16).frame(width: 20, height: 18)
          .foregroundStyle(chosen ? BurnTheme.onAccent : tint ?? .secondary)
        // No spacer before the spend: with the stack's two gaps around it, it left 20 pt and cut
        // names that fit. The name takes the room, its clock beside it.
        HStack(spacing: 7) {
          Text(title).fontWeight(bold ? .semibold : .regular).lineLimit(1)
          // Beside the name, outside it: a long name is cut, never its clock.
          if let flag { clockFlag(flag) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        spendText(spend, chosen: chosen)
      }
      // With the card's 4 pt, the icon and the spend where a page's stand in its pill.
      .padding(.vertical, 4).padding(.horizontal, 2)
      .foregroundStyle(chosen ? BurnTheme.onAccent : tint ?? .primary)
      .contentShape(Rectangle())
      .background(
        chosen ? BurnTheme.radar : Color.clear,
        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }
}

/// The other devices shown whose copy is late or could not be read, each named.
struct DeviceNotices: View {
  @Environment(UsageStore.self) private var store
  /// The harness of the page; none on the Overview.
  var agent: String? = nil
  var body: some View {
    ForEach(store.shownIssues(now: store.quotaCheckDate, agent: agent), id: \.name) { entry in
      let late: Bool = {
        if case .late = entry.issue { return true }
        return false
      }()
      PageNotice(
        tone: BurnTheme.warn, glyph: late ? "clock" : "alert",
        text: copyIssueText(name: entry.name, issue: entry.issue))
    }
  }
}

/// Each source of the page with its tokens and spend, as `EnvironmentSplit` on Windows.
struct DeviceSplit: View {
  let parts: [ShownPart]
  var body: some View {
    let total = max(parts.reduce(UInt64(0)) { $0 + $1.report.totals.totalTokens }, 1)
    let devices = Set(parts.map { $0.id.split(separator: ":").prefix(2).joined(separator: ":") })
    VStack(alignment: .leading, spacing: 12) {
      CardHeader(
        title: devices.count > 1
          ? tr("By device", "Par appareil") : tr("By environment", "Par environnement"),
        symbol: "monitor",
        tint: BurnTheme.monitor
      ) {
        Text(tr("Separate sources, added up", "Sources distinctes, additionnées"))
      }
      ForEach(parts) { part in
        VStack(alignment: .leading, spacing: 5) {
          HStack {
            Text(part.label).font(.system(size: 12, weight: .semibold))
            Spacer()
            Text(
              tokens(part.report.totals.totalTokens) + " tokens · "
                + currency(part.report.totals.totalCost)
            )
            .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary)
          }
          ShareBar(
            value: Double(part.report.totals.totalTokens) / Double(total), tint: BurnTheme.radar,
            height: 5)
        }
      }
    }
    .burnCard()
  }
}

/// The tooltip of the chevron that folds the other devices.
private func foldText(_ folded: Bool) -> String {
  folded
    ? tr("Show the devices", "Afficher les appareils")
    : tr("Hide the devices", "Masquer les appareils")
}
