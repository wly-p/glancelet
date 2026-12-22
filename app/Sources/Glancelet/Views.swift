import GlanceletCore
import SwiftUI

/// The display as it looks on the desk, with its yellow and blue zones.
struct DisplayPreview: View {
    @ObservedObject var screen: Screen
    var dimmed = false

    var body: some View {
        let frame = screen.frame
        return Canvas { context, size in
            let s = size.width / CGFloat(frame.width)
            var yellow = Path(), blue = Path()
            for y in 0..<frame.height {
                for x in 0..<frame.width where frame[x, y] {
                    let dot = CGRect(x: CGFloat(x) * s, y: CGFloat(y) * s, width: s * 0.88, height: s * 0.88)
                    if y < 16 { yellow.addRect(dot) } else { blue.addRect(dot) }
                }
            }
            context.fill(yellow, with: .color(Color(red: 1, green: 0.84, blue: 0.25)))
            context.fill(blue, with: .color(Color(red: 0.42, green: 0.82, blue: 1)))
        }
        // A fixed size: the menu squeezes flexible views when its other rows change.
        .frame(width: 244, height: 244 * CGFloat(frame.height) / CGFloat(frame.width))
        .opacity(dimmed ? 0 : 1)
        .padding(10)
        .background(.black, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityLabel("Display preview")
    }
}

struct MenuPanel: View {
    @ObservedObject var model: AppModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DisplayPreview(screen: model.screen, dimmed: model.paused)
            StatusRow(model: model)
            Picker("Style", selection: $model.style) {
                Text("Clock").tag(StyleChoice.clock)
                Text("System").tag(StyleChoice.system)
                Text("Usage").tag(StyleChoice.usage)
                Text("Rotate").tag(StyleChoice.rotate)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            LookOptions(model: model)
            Toggle("Show Claude Code when active", isOn: $model.showClaude)
            ClaudeOptions(model: model)
            if model.showClaude, !model.hooksInstalled {
                Button("Connect Claude Code…") { settings() }
            }
            Divider()
            HStack {
                Button { model.paused.toggle() } label: {
                    Label(model.paused ? "Resume" : "Pause", systemImage: model.paused ? "play.fill" : "pause.fill")
                }
                Spacer()
                Button { settings() } label: { Label("Settings", systemImage: "gearshape") }
                Button { NSApp.terminate(nil) } label: { Label("Quit", systemImage: "power") }
            }
            .labelStyle(.iconOnly)
        }
        .padding(14)
        .frame(width: 292)
    }

    private func settings() {
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
    }
}

/// How the chosen styles look, and which metrics the single-metric looks go through.
private struct LookOptions: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.style == .rotate {
            HStack(spacing: 12) {
                Text("Take turns")
                Spacer()
                ForEach(Style.allCases, id: \.self) { style in
                    Toggle(isOn: Binding(get: { model.rotation.contains(style) }, set: { model.setRotation(style, $0) })) { label(style) }
                        .disabled(model.rotation == [style])
                }
            }
            .toggleStyle(.checkbox)
        }
        if shows(.clock) {
            Picker("Clock look", selection: $model.clock) {
                Text("Numbers").tag(ClockLook.numbers)
                Text("Flip cards").tag(ClockLook.flip)
                Text("Eyes").tag(ClockLook.eyes)
                Text("Sun and moon").tag(ClockLook.sky)
            }
        }
        if shows(.system) { system }
    }

    private func shows(_ style: Style) -> Bool {
        model.style == .rotate ? model.rotation.contains(style) : model.style.rawValue == style.rawValue
    }

    private func label(_ style: Style) -> Text {
        switch style {
        case .clock: Text("Clock")
        case .system: Text("System")
        case .usage: Text("Usage")
        }
    }

    @ViewBuilder private var system: some View {
        Picker("System look", selection: $model.look) {
            Text("Numbers").tag(SystemLook.numbers)
            Text("Rings").tag(SystemLook.rings)
            Text("Blocks").tag(SystemLook.blocks)
            Text("Graph").tag(SystemLook.graph)
            Text("Face").tag(SystemLook.face)
            Text("Water").tag(SystemLook.water)
            Text("Three tanks").tag(SystemLook.tanks)
        }
        if model.look.takesTurns {
            HStack(spacing: 12) {
                Text("Show")
                Spacer()
                ForEach(Metric.allCases, id: \.self) { metric in
                    Toggle(metric.label, isOn: Binding(get: { model.metrics.contains(metric) }, set: { model.setMetric(metric, $0) }))
                        .disabled(model.metrics == [metric])
                }
            }
            .toggleStyle(.checkbox)
        }
    }
}

/// How Claude looks, and what its screens go through.
private struct ClaudeOptions: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Picker("Claude look", selection: $model.claudeLook) {
            Text("Eyes").tag(ClaudeLook.eyes)
            Text("Large words").tag(ClaudeLook.words)
            Text("Cat").tag(ClaudeLook.cat)
            Text("Scoreboard").tag(ClaudeLook.score)
            Text("Icon and time").tag(ClaudeLook.icons)
            Text("Classic eyes").tag(ClaudeLook.classic)
        }
        if model.showClaude {
            Picker("Claude shows", selection: $model.content) {
                Text("Status").tag(ClaudeContent.status)
                Text("Usage").tag(ClaudeContent.usage)
                Text("Status and usage in turn").tag(ClaudeContent.turns)
            }
        }
    }
}

private struct StatusRow: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let text = model.statusText
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(text.title).fontWeight(.medium)
                Spacer()
                if model.status == .off { Button("Connect") { model.setConnected(true) }.controlSize(.small) }
                if model.status == .failed(.noReply) { Button("Retry") { model.retry() }.controlSize(.small) }
            }
            if let advice = text.advice {
                Text(advice).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if case .choosePort(let ports) = model.status {
                ForEach(ports, id: \.self) { port in
                    Button((port as NSString).lastPathComponent) { model.usePort(port) }.buttonStyle(.link)
                }
            }
        }
    }

    private var color: Color {
        switch model.icon {
        case "eyes": .green
        case "exclamationmark.triangle": .orange
        default: .gray
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var confirming = false
    @State private var confirmingUsage = false

    var body: some View {
        TabView {
            Form {
                Toggle("Open at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")
            }
            .tabItem { Label("General", systemImage: "gearshape") }

            Form {
                Picker("Style", selection: $model.style) {
                    Text("Clock").tag(StyleChoice.clock)
                    Text("System").tag(StyleChoice.system)
                Text("Usage").tag(StyleChoice.usage)
                    Text("Rotate").tag(StyleChoice.rotate)
                }
                LookOptions(model: model)
                Slider(value: $model.brightness, in: 1...255) { Text("Brightness") }
            }
            .tabItem { Label("Display", systemImage: "display") }

            claude.tabItem { Label("Claude", systemImage: "bubble.left.and.text.bubble.right") }

            Form {
                Section { StatusRow(model: model) }
                if case .connected(let info) = model.status {
                    LabeledContent("Board", value: info.board)
                    LabeledContent("Screen", value: "\(info.width) × \(info.height)")
                    LabeledContent("Firmware", value: info.firmware == 0 ? String(localized: "Old") : "\(info.firmware)")
                }
                if model.status != .off {
                    Section {
                        Button("Disconnect") { model.setConnected(false) }
                    } footer: {
                        Text("Frees the serial port, for example to use the Arduino IDE.")
                    }
                }
            }
            .tabItem { Label("Device", systemImage: "cable.connector") }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 440)
    }

    private var claude: some View {
        Form {
            Section {
                Toggle("Show Claude Code when active", isOn: $model.showClaude)
                ClaudeOptions(model: model)
                Button("Preview all screens") { model.startTour() }
            }
            Section {
                LabeledContent("Usage limits") {
                    switch model.statusLine {
                    case .none: Text("Not connected")
                    case .ours: Text(model.hasUsage ? "Connected" : "Waiting for the first numbers")
                    case .other: Text("Another status line is in use")
                    }
                }
                if model.statusLine == .none { Button("Connect usage limits…") { confirmingUsage = true } }
                if model.statusLine == .ours { Button("Remove usage limits") { model.setStatusLine(false) } }
            } footer: {
                Text("Claude Code reports these only while it runs in a terminal, with a Pro, Max or Ultra plan.")
            }
            .confirmationDialog("Add a status line to Claude Code?", isPresented: $confirmingUsage) {
                Button("Add status line") { model.setStatusLine(true) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Glancelet adds a status line to \(model.hooks.path) that shows nothing and passes your usage limits to the app. A backup is saved first.")
            }
            Section {
                LabeledContent("Claude Code") {
                    Text(!model.hooksInstalled ? "Not connected" : model.heardFromClaude ? "Connected" : "Waiting for the first event")
                }
                if model.hooksInstalled {
                    Button("Remove Claude integration") { model.setHooks(false) }
                } else {
                    Button("Connect Claude Code…") { confirming = true }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Status stays on this Mac. Sessions that were already open may need a restart.")
                    if let error = model.eventError { Text(error).foregroundStyle(.orange) }
                    if let notice = model.notice { Text(notice).textSelection(.enabled) }
                }
            }
        }
        .confirmationDialog("Add hooks to Claude Code?", isPresented: $confirming) {
            Button("Add hooks") { model.setHooks(true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Glancelet adds \(ClaudeHooks.eventNames.count) hooks to \(model.hooks.path) that tell it when Claude is working, waiting or done. Your other settings stay as they are, and a backup is saved first.")
        }
    }
}
