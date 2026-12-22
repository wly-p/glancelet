import SwiftUI

@main
struct GlanceletApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(model: delegate.model)
        } label: {
            MenuIcon(model: delegate.model)
        }
        .menuBarExtraStyle(.window)

        Settings { SettingsView(model: delegate.model) }
    }
}

private struct MenuIcon: View {
    @ObservedObject var model: AppModel
    var body: some View { Image(systemName: model.icon).accessibilityLabel("Glancelet") }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var signals: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard model.start() else { return NSApp.terminate(nil) }
        for number in [SIGTERM, SIGINT] {  // leave the display animating however we are asked to quit
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.resume()
            signals.append(source)
        }
    }

    func applicationWillTerminate(_ notification: Notification) { model.shutDown() }
}
