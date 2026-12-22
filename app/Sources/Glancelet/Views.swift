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
        .frame(width: 296, height: 296 * CGFloat(frame.height) / CGFloat(frame.width))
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
                Text("Claude").tag(StyleChoice.claude)
                Text("Rotate").tag(StyleChoice.rotate)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            LookOptions(model: model)
            Divider()
            Toggle("Show Claude automatically", isOn: $model.showClaude)
            if !model.hooksInstalled {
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
        .frame(width: 344)
        .environment(\.locale, model.language.locale)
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
            HStack(spacing: 10) {
                ForEach(Style.allCases, id: \.self) { style in
                    Toggle(isOn: Binding(get: { model.rotation.contains(style) }, set: { model.setRotation(style, $0) })) { label(style) }
                        .disabled(model.rotation == [style])
                }
            }
            .toggleStyle(.checkbox)
        }
        if shows(.clock) {
            LookRow(selection: $model.clock, options: ClockLook.allCases, name: \.title) { Text("Clock look") }
        }
        if shows(.system) { system }
        if shows(.claude) { ClaudeParts(model: model) }
    }

    private func shows(_ style: Style) -> Bool {
        model.style == .rotate ? model.rotation.contains(style) : model.style.rawValue == style.rawValue
    }

    private func label(_ style: Style) -> Text {
        switch style {
        case .clock: Text("Clock")
        case .system: Text("System")
        case .claude: Text("Claude")
        }
    }

    @ViewBuilder private var system: some View {
        LookRow(selection: $model.look, options: SystemLook.allCases, name: \.title) { Text("System look") }
        if model.look.takesTurns {
            HStack(spacing: 12) {
                Text("System shows")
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

/// Whether status and usage show, each with a look of its own.
private struct ClaudeParts: View {
    @ObservedObject var model: AppModel

    var body: some View {
        row(.status, Text("Claude status"), $model.looks.status)
        row(.usage, Text("Claude usage"), $model.looks.usage)
    }

    private func row(_ part: ClaudePart, _ title: Text, _ look: Binding<ClaudeLook>) -> some View {
        LookRow(selection: look, options: [.eyes, .bigEyes, .words, .cat, .score, .icons], name: { $0.title(for: part) }) {
            Toggle(isOn: Binding(get: { model.parts.contains(part) }, set: { model.setPart(part, $0) })) { title }
                .toggleStyle(.checkbox)
                .disabled(model.parts == [part])
        }
    }
}

/// A label on the left and a list of looks on the right, all of the same width.
private struct LookRow<Look: Hashable, Label: View>: View {
    @Binding var selection: Look
    let options: [Look]
    let name: (Look) -> String
    @ViewBuilder let label: Label

    var body: some View {
        HStack {
            label
            Spacer()
            picker.labelsHidden().frame(width: 150, alignment: .trailing)
        }
    }

    @ViewBuilder private var picker: some View {
        let picker = Picker("Look", selection: $selection) {
            ForEach(options, id: \.self) { Text(LocalizedStringKey(name($0))).tag($0) }
        }
        #if compiler(>=6.2)  // Xcode 26, the first to know buttonSizing
        if #available(macOS 26, *) { picker.buttonSizing(.flexible) } else { picker }
        #else
        picker
        #endif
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
                if model.status == .off, model.installing == nil { Button("Connect") { model.setConnected(true) }.controlSize(.small) }
                if model.status == .failed(.noReply) { Button("Retry") { model.retry() }.controlSize(.small) }
            }
            if let advice = text.advice {
                Text(advice).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if model.needsSetup { Button("Setup guide…") { SetupWindow.show(model) }.controlSize(.small) }
            if case .choosePort(let ports) = model.status {
                ForEach(ports, id: \.self) { port in
                    Button((port as NSString).lastPathComponent) { model.usePort(port) }.buttonStyle(.link)
                }
            }
        }
    }

    private var color: Color {
        switch model.mood {
        case .ready: .green
        case .problem: .orange
        case .paused, .offline: .gray
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var confirmingUsage = false

    var body: some View {
        TabView {
            Form {
                Toggle("Open at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                Picker("Language", selection: $model.language) {
                    Text("Same as macOS").tag(Language.system)
                    Text(verbatim: "English").tag(Language.english)
                    Text(verbatim: "繁體中文").tag(Language.chinese)
                }
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")
            }
            .tabItem { Label("General", systemImage: "gearshape") }

            Form {
                Picker("Style", selection: $model.style) {
                    Text("Clock").tag(StyleChoice.clock)
                    Text("System").tag(StyleChoice.system)
                Text("Claude").tag(StyleChoice.claude)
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
                    LabeledContent("Firmware", value: info.firmware == 0 ? tr("Old") : "\(info.firmware)")
                }
                Section {
                    FirmwareControls(model: model)
                    Button("Setup guide…") { SetupWindow.show(model) }
                } footer: {
                    if case .connected(let info) = model.status, info.firmware < FirmwareImage.currentVersion { Text("Newer firmware is available for this Nano.") }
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
        .environment(\.locale, model.language.locale)
    }

    private func alert(_ alert: ClaudeAlert, _ title: Text, _ duration: Text) -> some View {
        HStack {
            Toggle(isOn: Binding(get: { model.alerts.contains(alert) }, set: { model.setAlert(alert, $0) })) { title }
                .toggleStyle(.checkbox)
            Spacer()
            duration.foregroundStyle(.secondary)
        }
    }

    private var claude: some View {
        Form {
            Section {
                ClaudeParts(model: model)
                Button("Preview all screens") { model.startTour() }
            }
            Section {
                Toggle("Show Claude automatically", isOn: $model.showClaude)
                Group {
                    alert(.waiting, Text("Waiting for you"), Text("Until you answer"))
                    alert(.done, Text("Done"), Text("15 seconds"))
                    alert(.failed, Text("Stopped"), Text("15 seconds"))
                    alert(.working, Text("Working"), Text("The whole time"))
                    alert(.limit, Text("Usage nearly spent"), Text("Now and again"))
                }
                .disabled(!model.showClaude)
            } footer: {
                Text("These take over from whatever is on the display.")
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
                    ConnectClaudeButton(model: model)
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Status stays on this Mac. Sessions that were already open may need a restart.")
                    if let error = model.eventError { Text(error).foregroundStyle(.orange) }
                    if let notice = model.notice { Text(notice).textSelection(.enabled) }
                }
            }
        }
    }
}
