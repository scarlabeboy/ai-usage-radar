import SwiftUI

struct MenuPopover: View {
  @Environment(UsageStore.self) private var store
  @Environment(\.openWindow) private var openWindow
  private var tab: String { store.selection }

  var body: some View {
    @Bindable var store = store
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Image(nsImage: AppLogo.window).resizable().interpolation(.high)
          .frame(width: 26, height: 26).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 1) {
          Text("AI Usage Radar").font(.system(size: 13, weight: .semibold))
          Text(store.quotaSource.label + " " + menuBarQuotaText(store.remainingPercent))
            .font(.system(size: 11)).foregroundStyle(BurnTheme.quotaMuted).monospacedDigit()
        }
        Spacer()
        if store.isLoading {
          ProgressView().controlSize(.small).accessibilityLabel("Updating usage")
        }
      }.padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 14)
      PopoverTabs(selection: $store.selection)
        .padding(.horizontal, 14).padding(.bottom, 14)
      ScrollView {
        Group {
          if tab == "summary" {
            OverviewView()
          } else if ["codex", "claude"].contains(tab) {
            HarnessView(agent: tab, compact: true)
          } else {
            SourceUsageView(agent: tab, compact: true)
          }
        }
        .id(tab)
        .transition(.opacity.combined(with: .offset(y: 6)))
        .padding(.horizontal, 14).padding(.bottom, 16)
      }
      .scrollIndicators(.never)
      .frame(height: ["codex", "claude"].contains(tab) ? 460 : 520)
      .animation(.smooth(duration: 0.25), value: tab)
      Rectangle().fill(BurnTheme.line).frame(height: 1)
      VStack(spacing: 10) {
        RefreshFooter(source: ["codex", "claude"].contains(tab) ? tab : "summary", compact: true)
        HStack(spacing: 8) {
          Button {
            store.selection = tab
            openWindow(id: "overview")
            NSApp.activate(ignoringOtherApps: true)
          } label: {
            Label("Open dashboard", systemImage: "macwindow")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(PopoverPillButtonStyle())
          SettingsLink {
            Image(systemName: "gearshape")
          }
          .buttonStyle(PopoverPillButtonStyle(square: true))
          .burnTip("Settings").accessibilityLabel("Settings")
          Button {
            NSApp.terminate(nil)
          } label: {
            Label("Quit", systemImage: "power")
          }
          .buttonStyle(PopoverPillButtonStyle())
          .burnTip("Quit AI Usage Radar").accessibilityLabel("Quit AI Usage Radar")
        }
      }.padding(.horizontal, 14).padding(.vertical, 12)
    }
    .frame(width: 440).background(.regularMaterial).foregroundStyle(BurnTheme.ink)
    .tint(BurnTheme.radar)
  }

}

private struct PopoverTabs: View {
  @Binding var selection: String
  @Namespace private var pill
  private let tabs: [(id: String, label: String)] = [
    ("summary", "General"), ("codex", "Codex"), ("claude", "Claude"), ("cursor", "Cursor"),
  ]
  var body: some View {
    HStack(spacing: 2) {
      ForEach(tabs, id: \.id) { tab in
        let active = selection == tab.id
        Button {
          withAnimation(.snappy(duration: 0.28)) { selection = tab.id }
        } label: {
          HStack(spacing: 5) {
            if tab.id == "summary" {
              Image(systemName: "square.grid.2x2").font(.system(size: 10, weight: .semibold))
            } else {
              HarnessIcon(agent: tab.id, size: 13)
            }
            Text(tab.label)
          }
          .font(.system(size: 12, weight: active ? .semibold : .medium))
          .foregroundStyle(active ? BurnTheme.ink : BurnTheme.quotaMuted)
          .frame(maxWidth: .infinity).padding(.vertical, 6)
          .background {
            if active {
              RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(BurnTheme.card)
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                .matchedGeometryEffect(id: "pill", in: pill)
            }
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
      }
    }
    .padding(3)
    .background(BurnTheme.track, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Harness")
  }
}

private struct PopoverPillButtonStyle: ButtonStyle {
  var square = false
  func makeBody(configuration: Configuration) -> some View {
    PopoverPill(configuration: configuration, square: square)
  }
}

private struct PopoverPill: View {
  let configuration: ButtonStyle.Configuration
  let square: Bool
  @State private var hovering = false
  var body: some View {
    configuration.label
      .font(.system(size: 12, weight: .medium))
      .padding(.horizontal, square ? 0 : 12).padding(.vertical, 8)
      .frame(width: square ? 34 : nil)
      .background(
        hovering || configuration.isPressed ? BurnTheme.track : BurnTheme.hover,
        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .strokeBorder(BurnTheme.cardStroke, lineWidth: 1)
      )
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
      .onHover { hovering = $0 }
      .animation(.easeOut(duration: 0.12), value: hovering)
  }
}

struct DashboardView: View {
  @Environment(UsageStore.self) private var store
  var body: some View {
    NavigationSplitView {
      DashboardSidebar()
        .navigationSplitViewColumnWidth(244)
        .toolbar(removing: .sidebarToggle)
        .background(SidebarLock(width: 244))
    } detail: {
      VStack(spacing: 0) {
        ScrollView {
          NativeUsageView(agent: store.selection == "summary" ? nil : store.selection)
            .id(store.selection)
            .transition(.opacity.combined(with: .offset(y: 8)))
            .padding(24).frame(maxWidth: 1280).frame(maxWidth: .infinity)
        }
        .animation(.smooth(duration: 0.3), value: store.selection)
        Divider()
        RefreshFooter(source: "summary").padding(.horizontal, 20).padding(.vertical, 9)
      }
      .background(BurnTheme.background)
      .navigationTitle(store.selection == "summary" ? "Overview" : harnessName(store.selection))
      .navigationSubtitle(store.periodSubtitle)
      .toolbar {
        // As in the Windows app's top bar: the page's logo before its title, without the glass
        // capsule macOS 26 gives toolbar items.
        if #available(macOS 26, *) {
          ToolbarItem(placement: .navigation) { titleLogo }.sharedBackgroundVisibility(.hidden)
        } else {
          ToolbarItem(placement: .navigation) { titleLogo }
        }
      }
    }
    .frame(minWidth: 980, minHeight: 650)
    .tint(BurnTheme.radar)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        PeriodPicker(width: 130).burnTip("Spend period")
      }
      ToolbarItemGroup(placement: .primaryAction) {
        Button {
          Task { await store.refreshAll(hard: true) }
        } label: {
          Label("Refresh", systemImage: "arrow.clockwise")
        }
        .burnTip(refreshHelp)
        SettingsLink { Label("Settings", systemImage: "gearshape") }.burnTip("Settings")
      }
    }
  }
}

extension DashboardView {
  fileprivate var titleLogo: some View {
    Group {
      if store.selection == "summary" {
        OverviewIcon(size: 22)
      } else {
        HarnessIcon(agent: store.selection, size: 22)
      }
    }
    .frame(width: 22, height: 22)
    .accessibilityHidden(true)
  }
}

/// Fixes the side bar width: on macOS 27 NavigationSplitView ignores its column bounds, so a drag
/// could hide the side bar for good or stretch it past its content. AppKit's split view item still
/// honors its own limits.
private struct SidebarLock: NSViewRepresentable {
  let width: CGFloat
  func makeNSView(context: Context) -> NSView { LockView(width: width) }
  func updateNSView(_ nsView: NSView, context: Context) {}

  final class LockView: NSView {
    let width: CGFloat
    init(width: CGFloat) {
      self.width = width
      super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      DispatchQueue.main.async { [weak self] in self?.lock() }
    }

    /// The split view may not exist yet when this view joins the window, so try again after each
    /// layout of the side bar (never during one) until the lock is in place.
    override func layout() {
      super.layout()
      DispatchQueue.main.async { [weak self] in self?.lock() }
    }

    private func lock() {
      var view = superview
      while let current = view, !(current is NSSplitView) { view = current.superview }
      guard let split = view as? NSSplitView,
        let item = (split.delegate as? NSSplitViewController)?.splitViewItems.first,
        item.canCollapse || item.minimumThickness != width || item.maximumThickness != width
      else { return }
      item.canCollapse = false
      item.minimumThickness = width
      item.maximumThickness = width
      split.setPosition(width, ofDividerAt: 0)
    }
  }
}

private struct DashboardSidebar: View {
  @Environment(UsageStore.self) private var store
  private let subscriptions = ["codex", "claude", "cursor"]
  private var others: [String] {
    store.knownAgents.filter { !subscriptions.contains($0) }
  }
  private var selection: Binding<String?> {
    Binding(get: { store.selection }, set: { if let value = $0 { store.selection = value } })
  }

  var body: some View {
    List(selection: selection) {
      Section("View") {
        row(id: "summary", title: "Overview") {
          OverviewIcon(size: 20)
        } trailing: {
          spend(store.sidebarSpend(for: nil))
        }
      }
      Section("Subscriptions") {
        ForEach(subscriptions, id: \.self) { agent in
          // As on Windows: the spend like any harness, then the quota under the name while read.
          VStack(alignment: .leading, spacing: 5) {
            row(id: agent, title: harnessName(agent)) {
              HarnessIcon(agent: agent, size: 20)
            } flag: {
              signInFlag(agent)
            } trailing: {
              spend(store.sidebarSpend(for: agent))
            }
            quotaLine(agent)
          }
          .tag(agent)
        }
      }
      if !others.isEmpty {
        Section("Harnesses") {
          ForEach(others, id: \.self) { agent in
            row(id: agent, title: harnessName(agent)) {
              HarnessIcon(agent: agent, size: 20)
            } trailing: {
              spend(store.sidebarSpend(for: agent))
            }
          }
        }
      }
    }
    .listStyle(.sidebar)
  }

  private func row<Icon: View, Flag: View, Trailing: View>(
    id: String, title: String, @ViewBuilder icon: () -> Icon,
    @ViewBuilder flag: () -> Flag = { EmptyView() },
    @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    HStack(spacing: 9) {
      icon()
      HStack(spacing: 6) {
        Text(title).lineLimit(1)
        flag()
      }
      Spacer(minLength: 6)
      trailing()
    }
    .padding(.vertical, 2)
    .tag(id)
  }

  @ViewBuilder private func spend(_ value: Double?) -> some View {
    if let value {
      Text(currency(value)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary)
    }
  }

  /// As in the Windows side bar: an alert when the sign-in has ended, a clock when it ends soon.
  @ViewBuilder private func signInFlag(_ agent: String) -> some View {
    if let alert = store.signInAlert(for: agent),
      let glyph = TitleGlyphs.images[alert.state == .ended ? "alert" : "clock"]
    {
      let verdict = signInVerdict(alert, now: store.quotaCheckDate)
      Image(nsImage: glyph).renderingMode(.template).resizable()
        .frame(width: 13, height: 13)
        .foregroundStyle(alert.state == .ended ? BurnTheme.behind : BurnTheme.warn)
        .burnTip(verdict.headline + " " + verdict.detail)
        .accessibilityLabel(verdict.headline)
    }
  }

  /// `QuotaPills` of the Windows app: the 5-hour session on the left while one is under way, the
  /// long window on the right, the label between; grey when the reading is not live. Claude and
  /// Codex only, whose quota is read.
  @ViewBuilder private func quotaLine(_ agent: String) -> some View {
    if let quota = store.quotaPills(for: agent) {
      QuotaPillsRow(quota: quota, selected: store.selection == agent, labelIndent: 29)
    }
  }
}

/// What the quota pills show, as `QuotaPills` of the Windows app: the 5-hour session while one
/// runs, its share left grey once its own reading is not live; the long window and its label. A
/// monthly quota (Codex Free) has no session: one left from a paid plan is not shown beside it.
struct QuotaPillsState: Equatable {
  let session: Double?
  let sessionStale: Bool
  let weekly: Double
  let stale: Bool
  let label: String
}

func quotaPillsState(weekly: Forecast, session: Forecast?, now: Date) -> QuotaPillsState {
  let monthly = isMonthlyQuota(weekly.window.windowMinutes)
  let session = monthly ? nil : session.flatMap { $0.reset > now ? $0 : nil }
  let stale = !weekly.isFresh(at: now)
  return QuotaPillsState(
    session: session?.remaining,
    sessionStale: stale || session.map { !$0.isFresh(at: now) } ?? false,
    weekly: weekly.remaining, stale: stale,
    label: session != nil ? "5h · Quota · 7d" : monthly ? "30d quota" : "7d quota")
}

/// `QuotaPills` of the Windows app, shared as there by the side bar and the overview's harness
/// list: the session pill, the label, the long-window pill, spread over the whole line. Without a
/// session the side bar lines the label up with the harness name.
struct QuotaPillsRow: View {
  let quota: QuotaPillsState
  var selected = false
  var labelIndent: CGFloat = 0

  var body: some View {
    let lastReading = quota.stale || quota.sessionStale
    HStack(spacing: 6) {
      if let session = quota.session {
        QuotaPill(remaining: session, stale: quota.sessionStale, selected: selected)
        Spacer(minLength: 4)
      }
      Text(quota.label).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
        .padding(.leading, quota.session == nil ? labelIndent : 0)
      Spacer(minLength: 4)
      QuotaPill(remaining: quota.weekly, stale: quota.stale, selected: selected)
    }
    .burnTip(lastReading ? "Last reading" : "")
    .accessibilityElement(children: .combine)
    .accessibilityValue(lastReading ? "Last reading" : "")
  }
}

/// One quota pill of the Windows side bar: the share left, coloured by `quotaPillTone`; solid,
/// white on its colour, on the selected row.
struct QuotaPill: View {
  let remaining: Double
  let stale: Bool
  var selected = false

  var body: some View {
    let colors = BurnTheme.pill(quotaPillTone(remaining: remaining, stale: stale))
    Text(remaining.formatted(.number.precision(.fractionLength(0))) + "%")
      .font(.system(size: 11, weight: .semibold)).monospacedDigit()
      .foregroundStyle(selected ? .white : colors.text)
      .padding(.horizontal, 7).padding(.vertical, 2)
      .background(selected ? colors.solid : colors.tint, in: Capsule())
      .fixedSize()
  }
}

struct QuotaSourceSettings: View {
  @Environment(UsageStore.self) private var store
  var body: some View {
    @Bindable var store = store
    Section("Menu bar quota") {
      Picker("Show remaining", selection: $store.quotaSource) {
        ForEach(QuotaSource.allCases) { source in
          Text(source.label).tag(source)
        }
      }
      Text(
        "The menu bar and the window toolbar show this remaining percentage. Codex uses the live weekly account meter, Claude uses its weekly limit, and Cursor uses promotional credits while those remain, otherwise the included allowance."
      )
      .font(.caption).foregroundStyle(.secondary)
    }
  }
}

struct SettingsView: View {
  var body: some View {
    TabView {
      Form {
        LoginItemSettings()
        AppearanceSettings()
        QuotaSourceSettings()
      }
      .formStyle(.grouped)
      .tabItem { Label("General", systemImage: "gearshape") }
      DataSettings()
        .tabItem { Label("Data", systemImage: "externaldrive") }
      Form { QuotaCollectionSettings() }
        .formStyle(.grouped)
        .tabItem { Label("Background", systemImage: "clock.arrow.circlepath") }
      Form { UpdateSettings() }
        .formStyle(.grouped)
        .tabItem { Label("Updates", systemImage: "arrow.down.circle") }
      AboutSettings()
        .tabItem { Label("About", systemImage: "info.circle") }
    }
    .frame(width: 560, height: 520)
    .tint(BurnTheme.radar)
  }
}

private struct AboutSettings: View {
  var body: some View {
    VStack(spacing: 14) {
      Spacer()
      Image(nsImage: AppLogo.window).resizable().interpolation(.high)
        .frame(width: 96, height: 96)
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .accessibilityHidden(true)
      VStack(spacing: 4) {
        Text("AI Usage Radar").font(.system(size: 22, weight: .bold, design: .rounded))
        Text("Version \(bundleVersionText())").font(.system(size: 12))
          .foregroundStyle(.secondary).monospacedDigit()
      }
      Text(
        "The usage and quotas of your AI coding agents, on your Mac. Usage is read from local logs and never sent to a server of ours."
      )
      .font(.system(size: 12)).foregroundStyle(.secondary)
      .multilineTextAlignment(.center).frame(maxWidth: 380)
      Link(destination: URL(string: "https://github.com/scarlabeboy/ai-usage-radar")!) {
        Label("GitHub repository", systemImage: "chevron.left.forwardslash.chevron.right")
      }
      .buttonStyle(.bordered)
      .controlSize(.regular)
      Spacer()
      Text("MIT licensed · Based on Agent Burn by Melvynx").font(.system(size: 11))
        .foregroundStyle(.tertiary)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

private struct DataSettings: View {
  @Environment(UsageStore.self) private var store
  /// Read by `CLIClient.renewsClaudeSignIn` on every CLI run.
  @AppStorage("claudeRenew") private var claudeRenew = false
  var body: some View {
    @Bindable var store = store
    Form {
      Section("Data source") {
        TextField(
          "CLI executable", text: $store.customPath, prompt: Text("Bundled ai-usage-radar-cli")
        )
        .burnTip("Absolute path to the native ai-usage-radar-cli executable")
        Button("Choose executable…") {
          let panel = NSOpenPanel()
          panel.canChooseDirectories = false
          panel.allowsMultipleSelection = false
          panel.message = "Choose the native ai-usage-radar-cli executable."
          if panel.runModal() == .OK, let url = panel.url { store.customPath = url.path }
        }
        Toggle("Use cached pricing and limits", isOn: $store.offline)
        Text(
          "Cached mode skips live subscription requests. Otherwise, the CLI may contact pricing and harness providers."
        )
        .font(.caption).foregroundStyle(.secondary)
        Toggle("Renew the Claude Code sign-in", isOn: $claudeRenew)
        Text(
          "Keeps the Claude quota readable if you only use the Claude apps, not the claude command. It can sign out that command if it is open at the same time."
        )
        .font(.caption).foregroundStyle(.secondary)
      }
      Section("Log folders") {
        TextField("Codex homes", text: $store.codexHomes, axis: .vertical)
          .lineLimit(2...4).font(.system(.caption, design: .monospaced))
        Text(
          "Comma-separated Codex folders. The normal ~/.codex folder is included alongside the launching profile. Sessions and archived sessions are read by the CLI."
        )
        .font(.caption).foregroundStyle(.secondary)
      }
      Section("Refresh") {
        Picker("Automatically refresh", selection: $store.refreshMinutes) {
          Text("Every minute").tag(1)
          Text("Every 5 minutes").tag(5)
          Text("Every 15 minutes").tag(15)
          Text("Every 30 minutes").tag(30)
        }
        Button(store.isLoading ? "Refreshing…" : "Apply and refresh") {
          Task { await store.refreshAll() }
        }
      }
    }
    .formStyle(.grouped)
  }
}
