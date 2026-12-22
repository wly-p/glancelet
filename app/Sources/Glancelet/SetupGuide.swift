import GlanceletCore
import SwiftUI

/// Walks through wiring, plugging in, the firmware and Claude Code.
struct SetupGuide: View {
    @ObservedObject var model: AppModel
    let close: () -> Void
    @State var step = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 6) {
                ForEach(0..<4) { i in Capsule().fill(i <= step ? Color.accentColor : Color.secondary.opacity(0.25)).frame(height: 4) }
            }
            .accessibilityHidden(true)
            Group {
                switch step {
                case 0: wiring
                case 1: plugging
                case 2: firmware
                default: claude
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack {
                if step > 0 { Button("Back") { step -= 1 }.disabled(model.installing != nil) }
                Spacer()
                if step < 3 { Button("Next") { step += 1 }.keyboardShortcut(.defaultAction).disabled(model.installing != nil) }
                else { Button("Finish") { close() }.keyboardShortcut(.defaultAction) }
            }
        }
        .padding(24)
        .frame(width: 520, height: 440)
        .environment(\.locale, model.language.locale)
    }

    private func title(_ text: LocalizedStringKey) -> some View { Text(text).font(.title2.weight(.semibold)) }
    private func note(_ text: LocalizedStringKey) -> some View { Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }

    private var wiring: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Connect the display")
            note("Keep the Nano unplugged and connect four wires.")
            WiringDiagram()
            Label("Follow the labels printed on your display. On some, GND and VCC are the other way round, and swapping them can destroy it.", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var plugging: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Plug in the Nano")
            note("Use a USB cable that carries data; some only charge. If macOS asks about an accessory, choose Allow.")
            PortWatcher { ports in
                if ports.isEmpty { Label("Waiting for the Nano…", systemImage: "cable.connector").foregroundStyle(.secondary) }
                else { Label("The Nano is there.", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
            }
            .font(.title3).padding(.top, 8)
        }
    }

    private var firmware: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Install the firmware")
            note("The Nano needs a small program that draws what your Mac sends. This takes about ten seconds.")
            if model.connected, model.installing == nil {
                Label("The firmware is installed.", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.title3)
                if case .connected(let info) = model.status, !info.displayFound {
                    Label("Display not found", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    note("The Nano works. Check the four wires to the display.")
                } else {
                    note("You should now see a picture on the display.")
                }
            } else {
                FirmwareControls(model: model)
            }
        }
    }

    private var claude: some View {
        VStack(alignment: .leading, spacing: 12) {
            title("Show Claude Code")
            note("Optional. Glancelet can tell you when Claude is waiting for you, working or done.")
            if model.hooksInstalled {
                Label("Claude Code is connected.", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.title3)
            } else {
                ConnectClaudeButton(model: model)
                note("You can also do this later in Settings > Claude.")
            }
            if let notice = model.notice { Text(notice).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            Spacer()
            note("Glancelet lives in the menu bar. Click the eyes to choose what the display shows.")
        }
    }
}

/// Looks for boards once a second while it is on screen.
private struct PortWatcher<Content: View>: View {
    @ViewBuilder let content: ([String]) -> Content
    @State private var ports = PortFinder.candidates()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View { content(ports).onReceive(timer) { _ in ports = PortFinder.candidates() } }
}

/// The install button, its progress, and what went wrong.
struct FirmwareControls: View {
    @ObservedObject var model: AppModel
    @State private var confirming: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let progress = model.installing {
                ProgressView(value: progress) { Text("Installing firmware…") }
                Text("Keep the Nano plugged in.").font(.callout).foregroundStyle(.secondary)
            } else {
                PortWatcher { ports in
                    if ports.isEmpty { Text("Plug in the Nano first.").foregroundStyle(.secondary) }
                    ForEach(ports, id: \.self) { port in
                        HStack {
                            Button("Install firmware…") { confirming = port }
                            if ports.count > 1 { Text((port as NSString).lastPathComponent).foregroundStyle(.secondary) }
                        }
                    }
                }
                if let problem = model.installProblem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .confirmationDialog("Replace the program on the Nano?", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }), presenting: confirming) { port in
            Button("Install") { model.installFirmware(on: port) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Whatever is on the board now will be erased.")
        }
    }
}

struct ConnectClaudeButton: View {
    @ObservedObject var model: AppModel
    @State private var confirming = false

    var body: some View {
        Button("Connect Claude Code…") { confirming = true }
            .confirmationDialog("Add hooks to Claude Code?", isPresented: $confirming) {
                Button("Add hooks") { model.setHooks(true) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Glancelet adds \(ClaudeHooks.eventNames.count) hooks to \(model.hooks.path) that tell it when Claude is working, waiting or done. Your other settings stay as they are, and a backup is saved first.")
            }
    }
}

private struct WiringDiagram: View {
    private let wires: [(display: String, nano: String, color: Color)] = [("GND", "GND", .gray), ("VCC", "5V", .red), ("SCL", "A5", .yellow), ("SDA", "A4", .blue)]

    var body: some View {
        HStack(spacing: 0) {
            board(Text("OLED display"), wires.map(\.display), .trailing)
            VStack(spacing: 0) {
                Color.clear.frame(height: 30)
                ForEach(wires, id: \.display) { wire in Capsule().fill(wire.color).frame(height: 5).frame(height: 30) }
            }
            .padding(.bottom, 6)  // as below the pins
            .frame(width: 150)
            board(Text(verbatim: "Arduino Nano"), wires.map(\.nano), .leading)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: wires.map { "\($0.display) – \($0.nano)" }.joined(separator: ", ")))
    }

    private func board(_ name: Text, _ pins: [String], _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            name.font(.headline).frame(maxWidth: .infinity).frame(height: 30)
            ForEach(pins, id: \.self) { pin in
                HStack(spacing: 6) {
                    if side == .leading { hole }
                    Text(verbatim: pin).font(.body.monospaced().weight(.semibold))
                    if side == .trailing { hole }
                }
                .frame(height: 30)
            }
        }
        .padding(.bottom, 6)
        .foregroundStyle(.white)
        .frame(width: 130)
        .background(Color(red: 0.1, green: 0.2, blue: 0.36), in: RoundedRectangle(cornerRadius: 10))
    }

    private var hole: some View { Circle().fill(Color(red: 0.9, green: 0.75, blue: 0.4)).frame(width: 11, height: 11).padding(.horizontal, 5) }
}

@MainActor
enum SetupWindow {
    private static var window: NSWindow?

    static func show(_ model: AppModel) {
        if window == nil {
            let new = NSWindow(contentViewController: NSHostingController(rootView: SetupGuide(model: model) { window?.close() }))
            new.styleMask = [.titled, .closable]
            new.isReleasedWhenClosed = false
            new.center()
            window = new
        } else if window?.isVisible == false {
            window?.contentViewController = NSHostingController(rootView: SetupGuide(model: model) { window?.close() })
        }
        window?.title = tr("Set up Glancelet")
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
