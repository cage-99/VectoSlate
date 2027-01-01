import SwiftUI
import InkWandCore

enum TargetApp: String, CaseIterable, Codable, Identifiable {
    case krita = "Krita"
    case tahoma2d = "Tahoma2D"

    var id: String { rawValue }
}

struct ControlDeckView: View {
    @ObservedObject var connection: TabletConnection
    @Binding var showsControls: Bool
    @Binding var controlsPosition: ControlsPosition
    @Binding var isFullscreen: Bool
    @Binding var showsOptionsPopover: Bool
    @State private var revealsControls = true
    @State private var controlsRevealTask: Task<Void, Never>?
    @AppStorage("inkwand.targetApp") private var targetApp: TargetApp = .krita

    private let controlItems = ControlDeckItem.allCases

    private var isVerticalLayout: Bool {
        controlsPosition == .left || controlsPosition == .right
    }

    var body: some View {
        GeometryReader { proxy in
            let deckInset: CGFloat = 8
            let isVertical = isVerticalLayout

            if isVertical {
                // Vertical layout for left/right positions
                let itemWidth: CGFloat = 120
                let encoderHeight: CGFloat = 280  // More space for taller buttons
                let encoderRowWidth = itemWidth - 16
                let collapsedHeight: CGFloat = 84
                let contentHeight = max(proxy.size.height - deckInset * 2, 0)
                let deckHeight = showsControls ? proxy.size.height : collapsedHeight + deckInset * 2

                controlDeckItemsVertical(
                    encoderHeight: encoderHeight,
                    encoderRowWidth: encoderRowWidth
                )
                .frame(
                    width: itemWidth,
                    height: showsControls ? contentHeight : collapsedHeight,
                    alignment: .top
                )
                .padding(deckInset)
                .frame(height: deckHeight, alignment: .top)
                .inkWandGlass(cornerRadius: ControlDeckMetrics.outerRadius)
                .frame(maxHeight: .infinity, alignment: .top)
                .animation(.snappy(duration: 0.22), value: showsControls)
            } else {
                // Horizontal layout for top/bottom positions
                let itemHeight = max(proxy.size.height - deckInset * 2, 64)
                let encoderRowHeight = max((itemHeight - 8) / 2, 26)
                let encoderWidth = max(encoderRowHeight * 8.2, 230)
                let collapsedWidth: CGFloat = 84
                let contentWidth = max(proxy.size.width - deckInset * 2, 0)
                let deckWidth = showsControls ? proxy.size.width : collapsedWidth + deckInset * 2

                controlDeckItemsHorizontal(
                    encoderWidth: encoderWidth,
                    encoderRowHeight: encoderRowHeight
                )
                .frame(
                    width: showsControls ? contentWidth : collapsedWidth,
                    height: itemHeight,
                    alignment: .trailing
                )
                .padding(deckInset)
                .frame(width: deckWidth, alignment: .trailing)
                .inkWandGlass(cornerRadius: ControlDeckMetrics.outerRadius)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .animation(.snappy(duration: 0.22), value: showsControls)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(
            minWidth: isVerticalLayout ? 120 : nil,
            maxWidth: isVerticalLayout ? 150 : .infinity,
            minHeight: isVerticalLayout ? nil : 82,
            maxHeight: isVerticalLayout ? .infinity : 150
        )
        .onAppear {
            revealsControls = showsControls
        }
        .onChange(of: showsControls) { _, isShowing in
            controlsRevealTask?.cancel()
            if isShowing {
                revealsControls = false
                controlsRevealTask = Task {
                    try? await Task.sleep(for: .milliseconds(140))
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        withAnimation(.snappy(duration: 0.12)) {
                            revealsControls = true
                        }
                    }
                }
            } else {
                withAnimation(.snappy(duration: 0.10)) {
                    revealsControls = false
                }
            }
        }
    }

    private func controlDeckItemsHorizontal(
        encoderWidth: CGFloat,
        encoderRowHeight: CGFloat
    ) -> some View {
        HStack(spacing: 10) {
            if revealsControls {
                Group {
                    ForEach(Array(controlItems.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            DeckDivider(isVertical: false)
                        }
                        controlItem(item, encoderWidth: encoderWidth, encoderRowHeight: encoderRowHeight)
                    }

                    DeckDivider(isVertical: false)
                }
                .transition(.opacity)
            }
            statusMenu
        }
        .frame(maxWidth: .infinity, alignment: controlsPosition == .right ? .trailing : .leading)
    }

    private func controlDeckItemsVertical(
        encoderHeight: CGFloat,
        encoderRowWidth: CGFloat
    ) -> some View {
        // Custom order for vertical layout: History, Tools, Brush (Pressure+Options are in separate mini-deck)
        let verticalItems: [ControlDeckItem] = [.history, .tools, .brush]

        return VStack(spacing: 12) {
            if revealsControls {
                Group {
                    ForEach(Array(verticalItems.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            DeckDivider(isVertical: true)
                        }
                        controlItemVertical(item, encoderHeight: encoderHeight, encoderRowWidth: encoderRowWidth)
                    }

                    DeckDivider(isVertical: true)
                }
                .transition(.opacity)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func controlItem(
        _ item: ControlDeckItem,
        encoderWidth: CGFloat,
        encoderRowHeight: CGFloat
    ) -> some View {
        switch item {
        case .history:
            historyControls
                .frame(minWidth: 98, maxWidth: .infinity)
        case .brush:
            brushSettingControls(encoderWidth: encoderWidth, encoderRowHeight: encoderRowHeight)
                .frame(width: encoderWidth)
                .layoutPriority(1)
        case .tools:
            toolControls
                .frame(minWidth: 98, maxWidth: .infinity)
        case .pressure:
            pressureReadout
                .frame(width: 96)
        }
    }

    @ViewBuilder
    private func controlItemVertical(
        _ item: ControlDeckItem,
        encoderHeight: CGFloat,
        encoderRowWidth: CGFloat
    ) -> some View {
        switch item {
        case .history:
            historyControlsVertical
                .frame(minHeight: 98, maxHeight: .infinity)
        case .brush:
            brushSettingControlsVertical(encoderHeight: encoderHeight, encoderRowWidth: encoderRowWidth)
                .frame(height: encoderHeight)
                .layoutPriority(1)
        case .tools:
            toolControlsVertical
                .frame(minHeight: 98, maxHeight: .infinity)
        case .pressure:
            pressureReadoutVertical
                .frame(height: 96)
        }
    }

    private var historyControls: some View {
        HStack(spacing: 10) {
            PadButton(systemName: "arrow.uturn.backward") {
                connection.sendPadAction(.undo)
            }

            PadButton(systemName: "arrow.uturn.forward") {
                connection.sendPadAction(.redo)
            }
        }
    }

    private var historyControlsVertical: some View {
        VStack(spacing: 10) {
            PadButton(systemName: "arrow.uturn.backward") {
                connection.sendPadAction(.undo)
            }
            .frame(height: 100)

            PadButton(systemName: "arrow.uturn.forward") {
                connection.sendPadAction(.redo)
            }
            .frame(height: 100)
        }
    }

    private func brushSettingControls(encoderWidth: CGFloat, encoderRowHeight: CGFloat) -> some View {
        VStack(spacing: 6) {
            relativeInputRow(
                title: L("Brush size"),
                width: encoderWidth,
                height: encoderRowHeight,
                decrementAction: .brushSmaller,
                incrementAction: .brushLarger
            )

            relativeInputRow(
                title: L("Opacity level"),
                width: encoderWidth,
                height: encoderRowHeight,
                decrementAction: .opacityLower,
                incrementAction: .opacityHigher
            )
            .disabled(targetApp == .tahoma2d)
            .opacity(targetApp == .tahoma2d ? 0.45 : 1.0)
            .overlay(
                Group {
                    if targetApp == .tahoma2d {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(.white.opacity(0.35), lineWidth: 1)
                    }
                }
            )
        }
    }

        private func brushSettingControlsVertical(encoderHeight: CGFloat, encoderRowWidth: CGFloat) -> some View {
        VStack(spacing: 8) {
            CircularDialControl(
                size: encoderRowWidth * 0.95,
                title: L("Brush size"),
                onIncrement: { connection.sendPadAction(.brushLarger) },
                onDecrement: { connection.sendPadAction(.brushSmaller) }
            )

            CircularDialControl(
                size: encoderRowWidth * 0.95,
                title: L("Opacity level"),
                onIncrement: { connection.sendPadAction(.opacityHigher) },
                onDecrement: { connection.sendPadAction(.opacityLower) }
            )
            .disabled(targetApp == .tahoma2d)
            .opacity(targetApp == .tahoma2d ? 0.45 : 1.0)
            .overlay(
                Group {
                    if targetApp == .tahoma2d {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(.white.opacity(0.35), lineWidth: 1)
                    }
                }
            )
        }
        .padding(.vertical, 4)
        .frame(height: encoderHeight)
        .layoutPriority(1)
    }

    private func relativeInputRow(
        title: String,
        width: CGFloat,
        height: CGFloat,
        decrementAction: PadAction,
        incrementAction: PadAction
    ) -> some View {
        HorizontalRelativeInputControl(
            width: width,
            height: height,
            stepDistance: 18,
            title: title,
            accessibilityLabel: String(format: L("%@ encoder"), title),
            accessibilityHint: L("Drag right to increase. Drag left to decrease.")
        ) { event in
            connection.sendPadAction(event == .decrement ? decrementAction : incrementAction)
        }
    }

    private var toolControls: some View {
        HStack(spacing: 10) {
            ToolPadButton(systemName: "pencil.tip", label: L("PEN"), isActive: connection.tool == .pen) {
                if connection.tool != .pen {
                    connection.setTool(.pen)
                }
            }

            ToolPadButton(systemName: "eraser", label: L("ERASE"), isActive: connection.tool == .eraser) {
                if connection.tool != .eraser {
                    connection.setTool(.eraser)
                }
            }
        }
    }

    private var toolControlsVertical: some View {
        VStack(spacing: 10) {
            ToolPadButton(systemName: "pencil.tip", label: L("PEN"), isActive: connection.tool == .pen) {
                if connection.tool != .pen {
                    connection.setTool(.pen)
                }
            }
            .frame(height: 100)

            ToolPadButton(systemName: "eraser", label: L("ERASE"), isActive: connection.tool == .eraser) {
                if connection.tool != .eraser {
                    connection.setTool(.eraser)
                }
            }
            .frame(height: 100)
        }
    }

    private var pressureReadout: some View {
        ReadoutPanel(
            title: L("PRESSURE"),
            value: formattedPressure,
            footnote: String(format: L("TILT %@"), formattedTilt),
            progress: connection.lastPressure
        )
    }

    private var pressureReadoutVertical: some View {
        ReadoutPanel(
            title: L("PRESSURE"),
            value: formattedPressure,
            footnote: String(format: L("TILT %@"), formattedTilt),
            progress: connection.lastPressure
        )
        .frame(width: 76, height: 76)
    }

    private var statusMenu: some View {
        Button {
            showsOptionsPopover.toggle()
        } label: {
            StatusOptionsModule(
                color: statusColor,
                stateText: connection.state.rawValue,
                transport: connection.activeTransportLabel
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .inkWandGlass(cornerRadius: ControlDeckMetrics.innerRadius, interactive: true)
            .contentShape(ControlDeckMetrics.buttonShape)
        }
        .buttonStyle(.plain)
        .frame(
            width: ControlDeckMetrics.optionsButtonWidth,
            height: isVerticalLayout ? 60 : nil
        )
        .layoutPriority(1.0)
        .popover(isPresented: $showsOptionsPopover, attachmentAnchor: .rect(.bounds), arrowEdge: arrowEdgeForPopover) {
            ControlOptionsPanel(
                connection: connection,
                mode: $connection.mode,
                deviceMode: $connection.deviceMode,
                showsControls: $showsControls,
                targetApp: $targetApp,
                isFullscreen: $isFullscreen
            )
            .presentationCompactAdaptation(.popover)
        }
    }

    private var arrowEdgeForPopover: Edge {
        switch controlsPosition {
        case .top: return .top
        case .bottom: return .bottom
        case .left: return .leading
        case .right: return .trailing
        }
    }

    private var statusColor: Color {
        switch connection.state {
        case .connected:
            return .green
        case .connecting, .searching, .pairing, .authenticating:
            return .yellow
        case .waiting:
            return .orange
        case .failed:
            return .red
        }
    }

    private var formattedPressure: String {
        "\(Int((connection.lastPressure * 100).rounded()))%"
    }

    private var formattedTilt: String {
        "\(Int(connection.lastTiltDegrees.rounded()))°"
    }
}

#Preview("Control deck") {
    ControlDeckView(
        connection: TabletConnection(),
        showsControls: .constant(true),
        controlsPosition: .constant(.top),
        isFullscreen: .constant(false),
        showsOptionsPopover: .constant(false)
    )
    .padding()
    .background(Color.black)
    .preferredColorScheme(.dark)
}

#Preview("Collapsed control deck") {
    ControlDeckView(
        connection: TabletConnection(),
        showsControls: .constant(false),
        controlsPosition: .constant(.bottom),
        isFullscreen: .constant(false),
        showsOptionsPopover: .constant(false)
    )
    .frame(width: 420, height: 104)
    .padding()
    .background(Color.black)
    .preferredColorScheme(.dark)
}
