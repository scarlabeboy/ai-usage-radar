import AppKit
import SwiftUI

/// A Windows glyph drawn in the text colour.
private struct GlyphImage: View {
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

/// Other devices (Settings › Data › Other devices), as `DeviceSettings.tsx` on Windows: this
/// Mac's name, then the other computers, each with its kind, name and the folder where the user
/// puts its copies. A folder that is not one of that kind is refused with a message.
struct DeviceSettings: View {
  @Environment(UsageStore.self) private var store
  @State private var ownName = ""
  @State private var ownProblem: String?
  @FocusState private var ownNameFocused: Bool
  @State private var draft: DeviceDraft?
  @State private var problem: String?
  @State private var checking = false

  var body: some View {
    Section("Other devices") {
      LabeledContent {
        TextField("Name of this Mac", text: $ownName, prompt: Text(defaultDeviceName))
          .labelsHidden().frame(width: 180)
          .focused($ownNameFocused)
          .onSubmit(saveOwnName)
          .onChange(of: ownNameFocused) { _, focused in if !focused { saveOwnName() } }
      } label: {
        Text("Name of this Mac")
        Text("Shown in the side bar. Left empty, it keeps the default name.")
      }
      if let ownProblem { Text(ownProblem).font(.caption).foregroundStyle(.red) }
      LabeledContent {
        if store.devices.count < maxDevices {
          Button("Add a device…") { start(DeviceDraft(kind: .windows, name: "", folder: "")) }
            .disabled(draft != nil)
        }
      } label: {
        Text("Devices")
        Text("Other computers whose usage you copy into a folder, with the tool of your choice.")
      }
      ForEach(store.devices) { device in
        HStack(spacing: 8) {
          GlyphImage(name: "monitor").foregroundStyle(.secondary)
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
          .accessibilityLabel("Edit \(device.name)").help("Edit \(device.name)")
          Button {
            store.devices.removeAll { $0.id == device.id }
          } label: {
            Image(systemName: "minus.circle")
          }
          .buttonStyle(.borderless).disabled(draft != nil)
          .accessibilityLabel("Remove \(device.name)").help("Remove \(device.name)")
        }
      }
      if let current = draft { form(current) }
      Text(
        "Only the usage and costs of these devices are read, never their quotas. The copies are read again at each refresh, in offline mode too; the date of the latest shows on the device."
      )
      .font(.caption).foregroundStyle(.secondary)
    }
    .onAppear { ownName = store.thisDeviceName ?? "" }
  }

  @ViewBuilder private func form(_ current: DeviceDraft) -> some View {
    Picker(
      "Type",
      selection: Binding(
        get: { current.kind },
        set: { kind in
          start(DeviceDraft(id: current.id, kind: kind, name: current.name, folder: current.folder))
        })
    ) {
      ForEach(DeviceKind.allCases) { Text($0.label).tag($0) }
    }
    .disabled(current.id != nil)
    TextField(
      "Name",
      text: Binding(
        get: { draft?.name ?? "" },
        set: { name in
          draft?.name = name
          problem = nil
        }),
      prompt: Text(current.kind.placeholder))
    LabeledContent {
      Button("Browse…", action: browse)
    } label: {
      Text("Folder")
      Text(current.kind.help)
    }
    if !current.folder.isEmpty {
      Text(current.folder).font(.system(.caption, design: .monospaced)).lineLimit(1)
        .truncationMode(.middle).help(current.folder)
    }
    if let problem { Text(problem).font(.caption).foregroundStyle(.red) }
    HStack {
      Spacer()
      Button("Cancel") {
        draft = nil
        problem = nil
      }
      Button(current.id == nil ? "Add" : "Save", action: submit)
        .buttonStyle(.borderedProminent).disabled(checking)
    }
  }

  /// Empty gives the default name back; a name another device has is refused.
  private func saveOwnName() {
    let shown = cleanDeviceName(ownName)
    let refused =
      shown.isEmpty ? nil : deviceNameProblem(shown, devices: store.devices, thisName: "")
    ownProblem = refused?.text
    guard refused == nil else { return }
    store.thisDeviceName = shown.isEmpty ? nil : shown
  }

  /// Any change to the form clears the last message, which no longer matches what is filled in.
  private func start(_ next: DeviceDraft) {
    draft = next
    problem = nil
  }

  private func browse() {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.message = "Folder of this device's copies"
    guard panel.runModal() == .OK, let path = panel.url?.standardizedFileURL.path else { return }
    draft?.folder = path
    problem = nil
  }

  private func submit() {
    guard let submitted = draft, !checking else { return }
    if let refused = deviceNameProblem(
      submitted.name, devices: store.devices, thisName: store.thisName, except: submitted.id)
    {
      problem = refused.text
      return
    }
    if submitted.folder.trimmingCharacters(in: .whitespaces).isEmpty {
      problem = "Choose the folder of its copies."
      return
    }
    if deviceFolderTaken(submitted.folder, devices: store.devices, except: submitted.id) {
      problem = "This folder is already another device's."
      return
    }
    checking = true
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
      checking = false
      // The form as it is now: a check that ends after Cancel or a change is not used.
      guard draft == submitted else { return }
      if let refused {
        problem = refused.refusal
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

/// The devices of the side bar, as on Windows: every device, the other devices in a card of
/// their own (each apart, with its two parts while it is chosen), then this Mac.
struct SidebarDevices: View {
  @Environment(UsageStore.self) private var store
  @AppStorage("sidebarDevicesFolded") private var folded = false

  var body: some View {
    let choice = store.deviceChoice
    Section("Devices") {
      row(
        title: "All devices", glyph: "devices", spend: allSpend, chosen: choice == .all
      ) { store.storedDeviceChoice = .all }
      HStack(spacing: 4) {
        row(
          title: "Other devices",
          detail: store.devices.count == 1 ? "1 device" : "\(store.devices.count) devices",
          glyph: nil, flag: folded ? firstIssue : nil,
          spend: store.devices.reduce(0) { $0 + store.deviceSpend($1.id) },
          chosen: choice == .others
        ) { store.storedDeviceChoice = .others }
        Button {
          folded.toggle()
          // A device chosen in the list would be hidden: the other devices together are chosen.
          if folded, case .device = choice { store.storedDeviceChoice = .others }
        } label: {
          Image(systemName: folded ? "chevron.right" : "chevron.down")
            .font(.system(size: 10, weight: .semibold)).frame(width: 18, height: 18)
        }
        .buttonStyle(.plain)
        .help(folded ? "Show the devices" : "Hide the devices")
        .accessibilityLabel(folded ? "Show the devices" : "Hide the devices")
      }
      if !folded {
        ForEach(store.devices) { device in
          let here: DevicePart?? = {
            if case .device(let id, let part) = choice, id == device.id { return part }
            return nil
          }()
          row(
            title: device.name, glyph: "monitor",
            flag: issue(device.id),
            spend: store.deviceSpend(device.id), chosen: here == .some(nil)
          ) { store.storedDeviceChoice = .device(device.id, part: nil) }
          .padding(.leading, 8)
          // Its two parts only while it is chosen: the list stays short.
          if here != nil, hasWsl(device.id) {
            HStack(spacing: 6) {
              ForEach([DevicePart.windows, .wsl], id: \.self) { part in
                partButton(device.id, part: part, chosen: here == .some(part))
              }
            }
            .padding(.leading, 22)
          }
        }
      }
      row(
        title: store.thisName, detail: "Current device", glyph: "monitor",
        spend: store.ownSidebarSpend, chosen: choice == .this
      ) { store.storedDeviceChoice = .this }
    }
  }

  private var allSpend: Double {
    (store.ownSidebarSpend ?? 0) + store.devices.reduce(0) { $0 + store.deviceSpend($1.id) }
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

  private func hasWsl(_ id: String) -> Bool {
    (store.deviceSources[id] ?? []).contains { DevicePart.wsl.contains($0.own) }
  }

  private func partButton(_ id: String, part: DevicePart, chosen: Bool) -> some View {
    Button(part.label) { store.storedDeviceChoice = .device(id, part: part) }
      .buttonStyle(.plain)
      .font(.system(size: 11, weight: chosen ? .semibold : .regular))
      .padding(.horizontal, 10).padding(.vertical, 4)
      .background(
        chosen ? BurnTheme.radar.opacity(0.22) : BurnTheme.hover,
        in: RoundedRectangle(cornerRadius: 6, style: .continuous))
  }

  private func row(
    title: String, detail: String? = nil, glyph: String?, flag: String? = nil, spend: Double?,
    chosen: Bool, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 7) {
        // The other devices together have no icon of their own, as on Windows: the room goes to
        // their name.
        if let glyph { GlyphImage(name: glyph).frame(width: 18, height: 18) }
        VStack(alignment: .leading, spacing: 1) {
          HStack(spacing: 6) {
            Text(title).lineLimit(1)
            if let flag {
              GlyphImage(name: "clock", size: 13).foregroundStyle(BurnTheme.warn)
                .help(flag).accessibilityLabel(flag)
            }
          }
          if let detail {
            Text(detail).font(.system(size: 10)).foregroundStyle(.secondary)
          }
        }
        Spacer(minLength: 6)
        if let spend {
          Text(currency(spend)).font(.system(size: 11)).monospacedDigit()
            .foregroundStyle(.secondary).fixedSize()
        }
      }
      .padding(.vertical, 3).padding(.horizontal, 6)
      .contentShape(Rectangle())
      .background(
        chosen ? BurnTheme.radar.opacity(0.22) : Color.clear,
        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(chosen ? .isSelected : [])
  }
}

/// The other devices shown whose copy is late or could not be read, each named.
struct DeviceNotices: View {
  @Environment(UsageStore.self) private var store
  var body: some View {
    ForEach(store.shownIssues(now: store.quotaCheckDate), id: \.name) { entry in
      HStack(spacing: 8) {
        if case .late = entry.issue {
          GlyphImage(name: "clock")
        } else {
          GlyphImage(name: "alert")
        }
        Text(copyIssueText(name: entry.name, issue: entry.issue))
          .fixedSize(horizontal: false, vertical: true)
      }
      .font(.system(size: 12)).foregroundStyle(BurnTheme.warm)
      .padding(12).frame(maxWidth: .infinity, alignment: .leading)
      .background(
        BurnTheme.warm.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
        title: devices.count > 1 ? "By device" : "By environment", symbol: "monitor"
      ) {
        Text("Separate sources, added up")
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
