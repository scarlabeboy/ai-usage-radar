import SwiftUI

@main
enum AgentBurnMain {
  @MainActor static func main() async {
    if CommandLine.arguments.contains("--collect-quotas") {
      do { try await QuotaCollector.collect() } catch {
        FileHandle.standardError.write(
          Data("Quota collection failed: \(error.localizedDescription)\n".utf8))
        exit(1)
      }
    } else {
      AgentBurnApp.main()
    }
  }
}

struct AgentBurnApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  @State private var store: UsageStore

  init() {
    let store = UsageStore()
    _store = State(initialValue: store)
    Task { await store.start() }
  }
  var body: some Scene {
    Window("AI Usage Radar", id: "overview") {
      DashboardView().environment(store).appLocale()
    }
    .defaultSize(width: 1240, height: 820)
    // Never narrower than its content: below it, macOS would cut both sides of the window.
    .windowResizability(.contentMinSize)
    .windowStyle(.titleBar)
    .windowToolbarStyle(.unified)
    .commands {
      UpdateCommands()
      UsageCommands(store: store)
    }
    MenuBarExtra {
      MenuPopover().environment(store).appLocale()
    } label: {
      // TimelineView in a MenuBarExtra label can continuously invalidate the status item.
      MenuBarLabel(figure: store.menuBarFigure)
    }
    .menuBarExtraStyle(.window)
    Settings { SettingsView().environment(store).appLocale() }
  }
}

struct UsageCommands: Commands {
  let store: UsageStore

  var body: some Commands {
    CommandMenu("Usage") {
      // As Ctrl+R on Windows: nothing while usage is read, the quotas alone can still be read.
      // Checked when pressed rather than greyed out, which a menu may not redraw.
      Button(tr("Refresh", "Actualiser")) {
        guard !store.isLoading else { return }
        Task { await store.refreshAll(hard: true) }
      }
      .keyboardShortcut("r")
      Button(tr("Refresh Quotas Only", "Actualiser seulement les quotas")) { Task { await store.collectQuotasNow(force: true) } }
        .keyboardShortcut("r", modifiers: [.command, .shift])
    }
  }
}
