import InkWandCore
import SwiftUI

enum ControlDeckMetrics {
    static let outerRadius: CGFloat = 24
    static let innerRadius: CGFloat = 16
    static let optionsButtonWidth: CGFloat = 60
    /// Tappable shape of one deck button. The glass is drawn as a background, so without
    /// an explicit content shape SwiftUI only hit-tests the icon/text inside the frame.
    static let buttonShape = RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
}

struct PadButton: View {
    let systemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .frame(minWidth: 44, maxWidth: .infinity, minHeight: 64, maxHeight: .infinity)
                .contentShape(ControlDeckMetrics.buttonShape)
                .inkWandGlass(cornerRadius: ControlDeckMetrics.innerRadius, interactive: true)
        }
        .buttonStyle(.plain)
        .contentShape(ControlDeckMetrics.buttonShape)
    }
}

struct ToolPadButton: View {
    let systemName: String
    let label: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        button
            .buttonStyle(.plain)
    }

    private var button: some View {
        Button(action: action) {
            VStack(spacing: 16) {
                Image(systemName: systemName)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(height: 20)

                Circle()
                    .fill(isActive ? .cyan.opacity(0.86) : .white.opacity(0.18))
                    .frame(width: 5, height: 5)
            }
            .foregroundStyle(isActive ? .white : .white.opacity(0.72))
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 64, maxHeight: .infinity)
            .contentShape(ControlDeckMetrics.buttonShape)
            .inkWandGlass(
                cornerRadius: ControlDeckMetrics.innerRadius,
                tint: isActive ? .cyan.opacity(0.42) : nil,
                interactive: true
            )
            .accessibilityLabel(label)
        }
        .contentShape(ControlDeckMetrics.buttonShape)
    }
}

struct StatusOptionsModule: View {
    let color: Color
    let stateText: String
    let transport: String

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 4) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(height: 18)

                Text(L("OPTIONS"))
                    .font(.system(size: 7, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Capsule()
                    .fill(.cyan.opacity(0.78))
                    .frame(width: 22, height: 2)
            }
            .foregroundStyle(.white.opacity(0.82))
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 5, height: 5)
                    .shadow(color: color.opacity(0.55), radius: 3)

                Text(transport)
                    .font(.system(size: 7, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
                    .minimumScaleFactor(0.58)
            }
            .frame(maxWidth: .infinity)
            .padding(.all, 8)
        }
        .frame(width: ControlDeckMetrics.optionsButtonWidth)
        .frame(minHeight: 64, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(format: L("%@, %@, options"), stateText, transport))
    }
}

struct ReadoutPanel: View {
    let title: String
    let value: String
    let footnote: String?
    let progress: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.white.opacity(0.54))

            Text(value)
                .font(.system(size: 18, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.94))
                .lineLimit(1)

            if let footnote {
                Text(footnote)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.64))
                    .lineLimit(1)
            }

            AccentMeter(progress: progress)
        }
        .frame(width: 76, alignment: .leading)
        .frame(minHeight: 64, maxHeight: .infinity)
        .padding(.horizontal, 10)
        .inkWandGlass(cornerRadius: ControlDeckMetrics.innerRadius, tint: .black.opacity(0.4))
    }
}

struct ControlOptionsPanel: View {
    @ObservedObject var connection: TabletConnection
    @Binding var mode: TabletConnectionMode
    @Binding var deviceMode: DeviceMode
    @Binding var showsControls: Bool
    @Binding var targetApp: TargetApp
    @Binding var isFullscreen: Bool
    @ObservedObject private var language = LanguageStore.shared
    @State private var showsComputerManager = false
    @AppStorage("inkwand.streamQualityPreset") private var streamQualityPreset: StreamQualityPreset = .balanced
    @AppStorage("inkwand.streamMaxWidth") private var streamMaxWidth: Double = 1600
    @AppStorage("inkwand.streamMaxHeight") private var streamMaxHeight: Double = 1200
    @AppStorage("inkwand.streamFrameRate") private var streamFrameRate: Double = 30
    @AppStorage("inkwand.streamQuality") private var streamQuality: Double = 0.55

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ControlOptionsRow(
                    title: L("Connection"),
                    subtitle: L("Transport mode"),
                    systemName: "antenna.radiowaves.left.and.right"
                ) {
                    Picker(L("Connection"), selection: $mode) {
                        ForEach(TabletConnectionMode.allCases) { mode in
                            Label(mode.rawValue, systemImage: mode.symbolName)
                                .tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }

                ControlOptionsRow(
                    title: L("Mode"),
                    subtitle: L("Tablet or screen"),
                    systemName: "rectangle.on.rectangle"
                ) {
                    Picker(L("Mode"), selection: $deviceMode) {
                        ForEach(DeviceMode.allCases, id: \.self) { mode in
                            Label(deviceModeTitle(mode), systemImage: deviceModeSymbol(mode))
                                .tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }

                if deviceMode == .graphicsDisplay {
                    ControlOptionsRow(
                        title: L("Fullscreen"),
                        subtitle: isFullscreen ? L("Enabled") : L("Disabled"),
                        systemName: "arrow.up.left.and.arrow.down.right"
                    ) {
                        Toggle(L("Fullscreen"), isOn: $isFullscreen)
                            .labelsHidden()
                    }

                    ControlOptionsRow(
                        title: L("Stream Quality"),
                        subtitle: streamQualitySubtitle,
                        systemName: "camera.filters"
                    ) {
                        Picker(L("Stream Quality"), selection: $streamQualityPreset) {
                            ForEach(StreamQualityPreset.allCases) { preset in
                                Label(L(preset.titleKey), systemImage: preset.symbol)
                                    .tag(preset)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .onChange(of: streamQualityPreset) { _, newValue in
                            // Apply preset values to custom fields when not custom
                            if newValue != .custom {
                                streamMaxWidth = newValue.maxWidth
                                streamMaxHeight = newValue.maxHeight
                                streamFrameRate = newValue.frameRate
                                streamQuality = newValue.quality
                            }
                            sendDisplayControl()
                        }
                    }

                    if streamQualityPreset == .custom {
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("Max Width")).font(.system(size: 13, weight: .semibold))
                                Slider(value: $streamMaxWidth, in: 640...2560, step: 80) { _ in sendDisplayControl() }
                                Text("\(Int(streamMaxWidth)) px").font(.system(size: 10)).foregroundStyle(.secondary)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("Max Height")).font(.system(size: 13, weight: .semibold))
                                Slider(value: $streamMaxHeight, in: 480...1920, step: 60) { _ in sendDisplayControl() }
                                Text("\(Int(streamMaxHeight)) px").font(.system(size: 10)).foregroundStyle(.secondary)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("Frame Rate")).font(.system(size: 13, weight: .semibold))
                                Slider(value: $streamFrameRate, in: 10...60, step: 5) { _ in sendDisplayControl() }
                                Text("\(Int(streamFrameRate)) fps").font(.system(size: 10)).foregroundStyle(.secondary)
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("JPEG Quality")).font(.system(size: 13, weight: .semibold))
                                Slider(value: $streamQuality, in: 0.25...0.95, step: 0.05) { _ in sendDisplayControl() }
                                Text(String(format: "%.0f%%", streamQuality * 100)).font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.leading, 38) // Align with ControlOptionsRow content
                    }
                }
            }

            ControlOptionsRow(
                title: L("Computer"),
                subtitle: selectedComputerSubtitle,
                systemName: "desktopcomputer"
            ) {
                Button(L("Manage")) {
                    showsComputerManager = true
                }
            }

            ControlOptionsRow(
                title: L("Controls"),
                subtitle: showsControls ? L("Visible") : L("Hidden"),
                systemName: showsControls ? "rectangle.topthird.inset.filled" : "rectangle.topthird.inset"
            ) {
                Toggle(L("Show Controls"), isOn: $showsControls)
                    .labelsHidden()
            }

            ControlOptionsRow(
                title: L("Target App"),
                subtitle: targetApp.rawValue,
                systemName: targetApp == .tahoma2d ? "eyedropper" : "paintbrush"
            ) {
                Picker(L("Target App"), selection: $targetApp) {
                    ForEach(TargetApp.allCases) { app in
                        Label(app.rawValue, systemImage: app == .tahoma2d ? "eyedropper" : "paintbrush")
                            .tag(app)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }

            ControlOptionsRow(
                title: L("Language"),
                subtitle: language.currentName,
                systemName: "globe"
            ) {
                Picker(L("Language"), selection: $language.code) {
                    ForEach(language.choices) { choice in
                        Text(choice.name).tag(choice.code)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
        }
        .padding(16)
        .sheet(isPresented: $showsComputerManager) {
            ComputerManagerSheet(connection: connection)
        }
    }

    private var selectedComputerSubtitle: String {
        guard let selectedServerID = connection.selectedServerID else {
            return L("Not selected")
        }
        return connection.trustedServerName(id: selectedServerID) ?? L("Selected")
    }

    private func deviceModeTitle(_ mode: DeviceMode) -> String {
        switch mode {
        case .graphicsTablet:
            return L("Graphics tablet")
        case .graphicsDisplay:
            return L("Graphics screen")
        }
    }

    private func deviceModeSymbol(_ mode: DeviceMode) -> String {
        switch mode {
        case .graphicsTablet:
            return "pencil.tip"
        case .graphicsDisplay:
            return "rectangle.on.rectangle"
        }
    }

    private var streamQualitySubtitle: String {
        switch streamQualityPreset {
        case .lowLatency:
            return L("Low latency")
        case .balanced:
            return L("Balanced")
        case .highQuality:
            return L("High quality")
        case .custom:
            return L("Custom")
        }
    }

    private func sendDisplayControl() {
        let preset = streamQualityPreset
        let control = DisplayControl(
            action: .update,
            maxWidth: preset == .custom ? streamMaxWidth : preset.maxWidth,
            maxHeight: preset == .custom ? streamMaxHeight : preset.maxHeight,
            framesPerSecond: preset == .custom ? streamFrameRate : preset.frameRate,
            quality: preset == .custom ? streamQuality : preset.quality
        )
        connection.sendDisplayControl(control)
    }
}

enum StreamQualityPreset: String, CaseIterable, Identifiable {
    case lowLatency = "Low Latency"
    case balanced = "Balanced"
    case highQuality = "High Quality"
    case custom = "Custom"

    var id: String { rawValue }

    var titleKey: String {
        rawValue
    }

    var symbol: String {
        switch self {
        case .lowLatency: return "hare"
        case .balanced: return "slider.horizontal.3"
        case .highQuality: return "camera.filters"
        case .custom: return "slider.horizontal.3"
        }
    }

    var maxWidth: Double {
        switch self {
        case .lowLatency: return 1280
        case .balanced: return 1600
        case .highQuality: return 1920
        case .custom: return 1600
        }
    }

    var maxHeight: Double {
        switch self {
        case .lowLatency: return 720
        case .balanced: return 1200
        case .highQuality: return 1080
        case .custom: return 1200
        }
    }

    var frameRate: Double {
        switch self {
        case .lowLatency: return 45
        case .balanced: return 30
        case .highQuality: return 20
        case .custom: return 30
        }
    }

    var quality: Double {
        switch self {
        case .lowLatency: return 0.45
        case .balanced: return 0.55
        case .highQuality: return 0.80
        case .custom: return 0.55
        }
    }
}

struct ComputerManagerSheet: View {
    @ObservedObject var connection: TabletConnection
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(L("Authorized Computers")) {
                    if connection.trustedServers.isEmpty {
                        Text(L("No computers authorized yet."))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(connection.trustedServers) { server in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label(server.name, systemImage: selectedIcon(for: server))
                                    Spacer()
                                    if connection.selectedServerID == server.peerID {
                                        Text(L("Selected"))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                HStack {
                                    Button(L("Connect")) {
                                        connection.reconnectToTrustedServer(id: server.peerID)
                                        dismiss()
                                    }
                                    .buttonStyle(.borderedProminent)

                                    Button(L("Forget"), role: .destructive) {
                                        connection.forgetTrustedServer(id: server.peerID)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section(L("Nearby Computers")) {
                    if connection.discoveredServers.isEmpty {
                        Text(L("No InkWand Server found on this Wi-Fi network."))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(connection.discoveredServers) { server in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(server.name)
                                    Text(connection.isTrusted(server) ? L("Already authorized") : L("Tap to request access"))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button(connection.isTrusted(server) ? L("Connect") : L("Request")) {
                                    connection.connectToServer(server)
                                    dismiss()
                                }
                            }
                        }
                    }
                }

                if !connection.trustedServers.isEmpty {
                    Section {
                        Button(L("Forget All Computers"), role: .destructive) {
                            connection.forgetAllTrustedServers()
                        }
                    }
                }
            }
            .navigationTitle(L("Computers"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Done")) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func selectedIcon(for server: TrustedPeer) -> String {
        connection.selectedServerID == server.peerID ? "checkmark.circle.fill" : "desktopcomputer"
    }
}

struct ControlOptionsRow<Control: View>: View {
    let title: String
    let subtitle: String
    let systemName: String
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.cyan.opacity(0.86))
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            control()
        }
        .frame(minHeight: 38)
    }
}

struct AccentMeter: View {
    let progress: Double

    var body: some View {
        let clampedProgress = min(max(progress, 0), 1)

        ZStack(alignment: .leading) {
            Capsule()
                .fill(.white.opacity(0.22))
            Capsule()
                .fill(.cyan.opacity(0.82))
                .frame(width: max(4, 58 * clampedProgress))
        }
        .frame(width: 58, height: 2)
    }
}

struct DeckDivider: View {
    let color: Color
    let thickness: CGFloat
    let isVertical: Bool

    init(color: Color = .white.opacity(0.08), thickness: CGFloat = 0.5, isVertical: Bool = true) {
        self.color = color
        self.thickness = thickness
        self.isVertical = isVertical
    }

    var body: some View {
        color
            .frame(width: isVertical ? nil : thickness, height: isVertical ? thickness : nil)
    }
}

#Preview("Pad buttons") {
    HStack(spacing: 12) {
        PadButton(systemName: "arrow.uturn.backward") {}
        ToolPadButton(systemName: "pencil.tip", label: "PEN", isActive: true) {}
        ToolPadButton(systemName: "eraser", label: "ERASE", isActive: false) {}
        StatusOptionsModule(color: .green, stateText: "Connected", transport: "Wi-Fi")
    }
    .frame(width: 380, height: 84)
    .padding()
    .background(Color.black)
    .preferredColorScheme(.dark)
}

#Preview("Readout panel") {
    ReadoutPanel(
        title: "PRESSURE",
        value: "74%",
        footnote: "TILT 18°",
        progress: 0.74
    )
    .padding()
    .background(Color.black)
    .preferredColorScheme(.dark)
}

#Preview("Options row") {
    VStack(alignment: .leading, spacing: 14) {
        ControlOptionsRow(
            title: L("Connection"),
            subtitle: L("Transport mode"),
            systemName: "antenna.radiowaves.left.and.right"
        ) {
            Picker("Connection", selection: .constant(TabletConnectionMode.auto)) {
                ForEach(TabletConnectionMode.allCases) { mode in
                    Label(mode.rawValue, systemImage: mode.symbolName)
                        .tag(mode)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
        }

        ControlOptionsRow(
            title: L("Controls"),
            subtitle: L("Visible"),
            systemName: "rectangle.topthird.inset.filled"
        ) {
            Toggle("Show Controls", isOn: .constant(true))
                .labelsHidden()
        }
    }
    .padding()
    .frame(width: 420)
    .preferredColorScheme(.dark)
}
