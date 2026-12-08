import SwiftUI

struct MenuPopover: View {
  @Environment(UsageStore.self) private var store
  @Environment(\.openWindow) private var openWindow
  /// The page of the window while this Mac has it, else General: the panel shows this Mac.
  private var tab: String {
    let page = store.selection
    return page == "summary" || store.knownAgents.contains(page)
      || store.ownSubscriptions.contains(page) ? page : "summary"
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Image(nsImage: AppLogo.window()).resizable().interpolation(.high)
          .frame(width: 26, height: 26).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 1) {
          Text("AI Usage Radar").font(.system(size: 13, weight: .semibold))
          Text(
            store.shownQuotaSource.map { $0.label + " " + menuBarQuotaText(store.remainingPercent) }
              ?? "No quota read"
          )
          .font(.system(size: 11)).foregroundStyle(BurnTheme.quotaMuted).monospacedDigit()
        }
        Spacer()
        if store.isLoading {
          ProgressView().controlSize(.small).accessibilityLabel("Updating usage")
        }
      }.padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 14)
      PopoverTabs(
        selection: Binding(get: { tab }, set: { store.selection = $0 }),
        shown: store.ownSubscriptions
      )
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
        RefreshFooter(compact: true)
        HStack(spacing: 8) {
          Button {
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
  /// The subscriptions shown, as in the side bar.
  let shown: [String]
  @Namespace private var pill
  private var tabs: [(id: String, label: String)] {
    [("summary", "General"), ("codex", "Codex"), ("claude", "Claude"), ("cursor", "Cursor")]
      .filter { $0.id == "summary" || shown.contains($0.id) }
  }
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

/// Narrower than the Windows app's 272, as far as "Other devices" and its spend still fit.
private let sidebarWidth: CGFloat = 264
/// The narrowest page the dashboard lays out whole (the Overview's spend and harness cards side
/// by side): a narrower window would have both its sides cut.
private let pageMinWidth: CGFloat = 770

struct DashboardView: View {
  @Environment(UsageStore.self) private var store
  var body: some View {
    NavigationSplitView {
      DashboardSidebar()
        .navigationSplitViewColumnWidth(sidebarWidth)
        .toolbar(removing: .sidebarToggle)
        .background(SidebarLock(width: sidebarWidth))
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
        RefreshFooter().padding(.horizontal, 20).padding(.vertical, 6)
          .background(.bar)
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
    .frame(minWidth: sidebarWidth + pageMinWidth, minHeight: 650)
    .tint(BurnTheme.radar)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        PeriodPicker(width: 130).burnTip("Spend period")
      }
      ToolbarItemGroup(placement: .primaryAction) {
        // As ⟳ on Windows: "…" and greyed out while usage is read.
        Button {
          Task { await store.refreshAll(hard: true) }
        } label: {
          Label("Refresh", systemImage: store.isLoading ? "ellipsis" : "arrow.clockwise")
        }
        .disabled(store.isLoading)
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

    /// Locked at once when the split view is already there, so its divider is never draggable
    /// (its resize arrows shown) until the next turn of the run loop.
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      lock()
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
      // The side bar's own view, from its split view item: the split view's first subview may be
      // the page, whose scroll bar stays the standard one.
      if let side = ((view as? NSSplitView)?.delegate as? NSSplitViewController)?.splitViewItems
        .first?.viewController.view
      {
        thinScroller(in: side)
      }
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

/// Gives the side bar's list the thin scroll bar of the Windows app, as By harness has
/// (`ThinScrollView`): the one macOS draws is a window's, far too wide beside the menu.
private func thinScroller(in view: NSView) {
  if let scroll = view as? NSScrollView {
    if !(scroll.verticalScroller is ThinScroller) {
      scroll.verticalScroller = ThinScroller()
      scroll.scrollerStyle = .legacy
      scroll.autohidesScrollers = true
    }
    return
  }
  for child in view.subviews { thinScroller(in: child) }
}

/// A 6 pt knob in the muted colour at 45 %, without a track, in a 10 pt gutter: the Windows
/// app's scroll bar. It can still be dragged.
private final class ThinScroller: NSScroller {
  override class func scrollerWidth(
    for controlSize: NSControl.ControlSize, scrollerStyle: NSScroller.Style
  ) -> CGFloat { 10 }

  override func draw(_ dirtyRect: NSRect) { drawKnob() }

  override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

  override func drawKnob() {
    let knob = rect(for: .knob)
    guard knob.height > 0 else { return }
    let bar = NSRect(x: bounds.maxX - 8, y: knob.minY + 2, width: 6, height: knob.height - 4)
    NSColor.secondaryLabelColor.withAlphaComponent(0.45).setFill()
    NSBezierPath(roundedRect: bar, xRadius: 3, yRadius: 3).fill()
  }
}

extension View {
  /// The page chosen, as on Windows: a pill filled with a darker shade of the accent, its text
  /// white.
  fileprivate func pagePill(_ chosen: Bool) -> some View {
    foregroundStyle(chosen ? Color.white : Color.primary)
      .listRowBackground(
        Group {
          if chosen {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(BurnTheme.navSelected)
              .padding(.horizontal, 10)
          }
        })
  }
}

private struct DashboardSidebar: View {
  @Environment(UsageStore.self) private var store
  private var others: [String] {
    store.pageAgents.filter { !subscriptionHarnesses.contains($0) }
  }
  private var selection: Binding<String?> {
    Binding(get: { store.selection }, set: { if let value = $0 { store.selection = value } })
  }

  var body: some View {
    List(selection: selection) {
      if !store.devices.isEmpty { SidebarDevices() }
      Section("View") {
        row(id: "summary", title: "Overview") {
          OverviewIcon(size: 20)
        } trailing: {
          spend(store.sidebarSpend(for: nil), chosen: store.selection == "summary")
        }
        .pagePill(store.selection == "summary")
      }
      if !store.shownSubscriptions.isEmpty {
        Section("Subscriptions") {
          ForEach(store.shownSubscriptions, id: \.self) { agent in
            // As on Windows: the spend like any harness, then the quota under the name while read.
            VStack(alignment: .leading, spacing: 5) {
              row(id: agent, title: harnessName(agent)) {
                HarnessIcon(agent: agent, size: 20)
              } flag: {
                signInFlag(agent)
              } trailing: {
                spend(store.sidebarSpend(for: agent), chosen: store.selection == agent)
              }
              quotaLine(agent)
            }
            .tag(agent)
            .pagePill(store.selection == agent)
          }
        }
      }
      if !others.isEmpty {
        Section("Harnesses") {
          ForEach(others, id: \.self) { agent in
            row(id: agent, title: harnessName(agent)) {
              HarnessIcon(agent: agent, size: 20)
            } trailing: {
              spend(store.sidebarSpend(for: agent), chosen: store.selection == agent)
            }
            .pagePill(store.selection == agent)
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

  @ViewBuilder private func spend(_ value: Double?, chosen: Bool = false) -> some View {
    if let value {
      Text(currency(value)).font(.system(size: 11)).monospacedDigit()
        .foregroundStyle(chosen ? Color.white : .secondary)
    }
  }

  /// As in the Windows side bar: an alert when the sign-in has ended, a clock when it ends soon.
  @ViewBuilder private func signInFlag(_ agent: String) -> some View {
    // Another device alone has no sign-in read, as no quota.
    if !store.deviceChoice.deviceOnly, let alert = store.shownSignInAlert(for: agent),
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
    if !store.deviceChoice.deviceOnly, let quota = store.quotaPills(for: agent) {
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
    Text(percentText(remaining.formatted(.appNumber.precision(.fractionLength(0)))))
      .font(.system(size: 11, weight: .semibold)).monospacedDigit()
      .foregroundStyle(selected ? .white : colors.text)
      .padding(.horizontal, 7).padding(.vertical, 2)
      .background(selected ? colors.solid : colors.tint, in: Capsule())
      .fixedSize()
  }
}

/// The settings, in the tabs of the Windows app; Accounts holds what the Windows tab does on a
/// Mac.
struct SettingsView: View {
  var body: some View {
    TabView {
      Form { ThemeSettings() }
        .formStyle(.grouped)
        .tabItem { Label("General", systemImage: "gearshape") }
      Form {
        Section("Background") {
          LoginItemSettings()
          AppearanceSettings()
        }
        MenuBarSettings()
        QuotaCollectionSettings()
      }
      .formStyle(.grouped)
      .tabItem { Label("Background", systemImage: "display") }
      DataSettings()
        .tabItem { Label("Data", systemImage: "externaldrive") }
      Form { AccountSettings() }
        .formStyle(.grouped)
        .tabItem { Label("Accounts", systemImage: "creditcard") }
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

/// The Quotas card of the Windows Accounts tab.
private struct AccountSettings: View {
  @Environment(UsageStore.self) private var store
  /// Read by `CLIClient.renewsClaudeSignIn` on every CLI run.
  @AppStorage("claudeRenew") private var claudeRenew = false
  var body: some View {
    @Bindable var store = store
    Section("Quotas") {
      // Shown off in offline mode, and kept for when it ends.
      Toggle(
        "Quota reading",
        isOn: Binding(get: { store.quotasOn }, set: { store.quotas = $0 })
      )
      .disabled(store.offline)
      Text(
        store.offline
          ? "Off in offline mode: quotas come from the Claude and Codex servers."
          : store.quotas
            ? "Claude Code and Codex gauges are read online every minute."
            : "Quotas are no longer read or shown; their history is kept for when they come back."
      )
      .font(.caption).foregroundStyle(.secondary)
      // Renewal only happens on an online quota reading: without one the switch has no effect.
      Toggle("Renew the Claude Code sign-in", isOn: $claudeRenew)
        .disabled(!store.quotasOn)
      Text(
        store.quotasOn
          ? "Keeps the Claude quota readable if you only use the Claude apps, not the claude command. It can sign out that command if it is open at the same time."
          : "No effect while quotas are not read online."
      )
      .font(.caption).foregroundStyle(.secondary)
    }
  }
}

/// The Harnesses card of the Windows settings (`HarnessSettings.tsx`): the harnesses read, the
/// ones turned off and the ones never seen, each read one with its switch.
private struct HarnessSettings: View {
  @Environment(UsageStore.self) private var store
  @State private var activeOpen = true
  @State private var disabledOpen = false
  @State private var undetectedOpen = false

  var body: some View {
    let groups = store.harnessGroups
    let lastActive = groups.active.count <= 1
    Section("Harnesses") {
      group("Active", groups.active, open: $activeOpen) { id in
        Toggle("Read \(harnessName(id))", isOn: Binding(get: { true }, set: { _ in disable(id) }))
          .disabled(lastActive)
          .burnTip(lastActive ? "At least one harness must stay active" : "")
      }
      group("Disabled", groups.disabled, open: $disabledOpen) { id in
        Toggle("Read \(harnessName(id))", isOn: Binding(get: { false }, set: { _ in enable(id) }))
      }
      group("Not detected", groups.undetected, open: $undetectedOpen)
      Text(
        "A disabled harness is no longer read (the scan is faster) and leaves the totals and quotas."
      )
      .font(.caption).foregroundStyle(.secondary)
    }
  }

  private func group(
    _ title: String, _ ids: [String], open: Binding<Bool>,
    control: ((String) -> some View)? = nil as ((String) -> EmptyView)?
  ) -> some View {
    DisclosureGroup(isExpanded: open) {
      if ids.isEmpty {
        Text("None").foregroundStyle(.secondary)
      }
      ForEach(ids, id: \.self) { id in
        HStack(spacing: 8) {
          HarnessIcon(agent: id, size: 18)
          Text(harnessName(id))
          Spacer()
          if let control {
            control(id).labelsHidden().toggleStyle(.switch).controlSize(.small)
          }
        }
        .opacity(control == nil ? 0.6 : 1)
      }
    } label: {
      // The whole title opens the group, as the Windows summary line does.
      (Text(title) + Text(" (\(ids.count))").foregroundStyle(.secondary))
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        .onTapGesture { withAnimation { open.wrappedValue.toggle() } }
    }
  }

  private func disable(_ id: String) {
    store.disabledHarnesses = (store.disabledHarnesses + [id]).sorted()
  }

  private func enable(_ id: String) {
    store.disabledHarnesses.removeAll { $0 == id }
  }
}

/// The About tab of the Windows app.
private struct AboutSettings: View {
  private let repository = URL(string: "https://github.com/scarlabeboy/ai-usage-radar")!
  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        Image(nsImage: AppLogo.window()).resizable().interpolation(.high)
          .frame(width: 96, height: 96)
          .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
          .accessibilityHidden(true)
        VStack(spacing: 4) {
          Text("AI Usage Radar").font(.system(size: 22, weight: .bold, design: .rounded))
          Text("Version \(bundleVersionText())").font(.system(size: 12))
            .foregroundStyle(.secondary).monospacedDigit()
        }
        Text("The usage and quotas of your AI coding agents, on your Mac.")
          .font(.system(size: 12)).foregroundStyle(.secondary)
          .multilineTextAlignment(.center).frame(maxWidth: 380)
        Link("GitHub repository ↗", destination: repository)
          .buttonStyle(.bordered).controlSize(.regular)
        // Where the app comes from, and whose logos it shows: below, smaller, apart from it.
        VStack(spacing: 8) {
          Text("Origins").font(.system(size: 12, weight: .semibold))
          Text(
            "Based on Agent Burn by Melvynx (MIT license): costs come from its CLI, adapted here. David's Windows fork of Agent Burn inspired some ideas."
          )
          .foregroundStyle(.secondary)
          HStack(spacing: 4) {
            Link("Agent Burn ↗", destination: URL(string: "https://github.com/Melvynx/agent-burn")!)
            Text("·").foregroundStyle(.secondary)
            Link("DavidSZD ↗", destination: URL(string: "https://github.com/DavidSZD/agent-burn")!)
          }
          Text("Logos").font(.system(size: 12, weight: .semibold)).padding(.top, 6)
          Text(
            "Agents: the logos of Claude Code, Codex and the others remain the marks of their owners; they only identify the agents read and imply no endorsement. AI Usage Radar is not affiliated with their publishers."
          )
          .foregroundStyle(.secondary)
          Link(
            "Credits and licenses ↗",
            destination: URL(string: repository.absoluteString + "#readme")!)
        }
        .font(.system(size: 11)).multilineTextAlignment(.center).frame(maxWidth: 420)
        .padding(.top, 12)
      }
      .padding(24)
      .frame(maxWidth: .infinity)
    }
  }
}

/// The Data tab of the Windows app.
private struct DataSettings: View {
  @Environment(UsageStore.self) private var store
  var body: some View {
    @Bindable var store = store
    Form {
      // The refresh comes first: under the offline switch it would look governed by it.
      Section("Data") {
        Picker("Refresh usage automatically", selection: $store.refreshMinutes) {
          ForEach(refreshChoices, id: \.self) { minutes in
            Text(minutes == 0 ? "Never" : "Every \(minutes) minutes").tag(minutes)
          }
        }
        Text(
          store.refreshMinutes > 0
            ? "Reads the harness logs again every \(store.refreshMinutes) minutes: keeps going in offline mode too, except for Cursor, read from its server."
            : "No regular reading: only at startup or with ⟳."
        )
        .font(.caption).foregroundStyle(.secondary)
        Toggle("Offline mode", isOn: $store.offline)
        Text(
          store.offline
            ? "On: quotas and updates paused, costs computed with the built-in prices (recent models may show $0). Harness logs are still read; Cursor, read from its server, is not."
            : "Off: quotas, current prices and updates are read online. On, the app makes no network call and computes costs with the built-in prices (recent models may show $0)."
        )
        .font(.caption).foregroundStyle(.secondary)
      }
      HarnessSettings()
      DataFolderSettings()
      DeviceSettings()
    }
    .formStyle(.grouped)
  }
}

/// The Data folders card of the Windows app (`DataFolderSettings.tsx`): more Claude Code and
/// Codex folders, each checked to hold that harness's data before it is added.
private struct DataFolderSettings: View {
  @Environment(UsageStore.self) private var store
  @State private var refused: String?

  var body: some View {
    Section("Data folders") {
      ForEach(extraFolderKinds, id: \.harness) { kind in
        let name = harnessName(kind.harness)
        LabeledContent {
          Button("Add a folder…") { add(kind.harness, marks: kind.marks) }
        } label: {
          Text("More \(name) folders")
          Text("Read besides the usual one; each must hold a \(kind.marks[0]) folder")
        }
        ForEach(store.extraFolders[kind.harness] ?? [], id: \.self) { path in
          HStack {
            Text(path).font(.system(.caption, design: .monospaced)).lineLimit(1)
              .truncationMode(.middle).help(path)
            Spacer()
            Button {
              store.extraFolders[kind.harness]?.removeAll { $0 == path }
            } label: {
              Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless).accessibilityLabel("Remove \(path)")
          }
        }
      }
      if let refused {
        Text(refused).font(.caption).foregroundStyle(.red)
      }
      Text(
        "Only usage and costs are read from these folders. Quotas and the plan stay those of the usual sign-in, so another account's quota is never mixed in. Removing a folder does not remove the days already kept in the history."
      )
      .font(.caption).foregroundStyle(.secondary)
    }
  }

  private func add(_ harness: String, marks: [String]) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    guard panel.runModal() == .OK, let path = panel.url?.standardizedFileURL.path else { return }
    guard folderHoldsData(harness: harness, path: path) else {
      refused =
        path.contains(",") || path != path.trimmingCharacters(in: .whitespacesAndNewlines)
        ? "That folder's path has a comma or ends with a space, which the reading cannot pass on: it was not added."
        : "That folder holds no \(harnessName(harness)) data (no \(marks[0]) folder inside): it was not added."
      return
    }
    refused = nil
    let current = store.extraFolders[harness] ?? []
    if !current.contains(path) { store.extraFolders[harness] = current + [path] }
  }
}
