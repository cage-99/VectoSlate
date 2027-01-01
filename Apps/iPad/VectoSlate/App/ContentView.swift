import InkWandCore
import SwiftUI

@MainActor
final class MiniDeckModel: ObservableObject {
    @Published var showsMiniDeck = true
    @Published var miniDeckFrame: CGRect = .zero
}

struct ContentView: View {
    @StateObject private var connection = TabletConnection()
    @State private var showsControls = true
    @AppStorage("inkwand.controlsPosition") private var controlsPosition: ControlsPosition = .top
    @State private var isFullscreen = false
    @State private var showsOptionsPopover = false
    @AppStorage("inkwand.targetApp") private var targetApp: TargetApp = .krita
    /// Observed so a language change re-renders every label, not just the picker.
    @ObservedObject private var language = LanguageStore.shared

    private let minimumControlsHeight: CGFloat = 82
    private let minimumControlsWidth: CGFloat = 84
    private let drawingOuterPadding: CGFloat = 16
    private let drawingAspectRatio: CGFloat = 16.0 / 9.0
    @StateObject private var miniDeckModel = MiniDeckModel()

    var body: some View {
        ZStack {
            if isFullscreen && connection.deviceMode == .graphicsDisplay {
                FullscreenDisplayView(
                    connection: connection,
                    onExitFullscreen: { isFullscreen = false }
                )
            } else {
                GeometryReader { proxy in
                    let (drawingSize, controlsSize) = layoutSizes(for: proxy.size)

                    Group {
                        switch controlsPosition {
                        case .top:
                            VStack(spacing: 0) {
                                controlsContent
                                    .frame(height: controlsSize.height)
                                    .zIndex(3)
                                drawingSurface
                                    .frame(width: drawingSize.width, height: drawingSize.height)
                                    .zIndex(0)
                            }
                            .frame(width: proxy.size.width, height: proxy.size.height)

                        case .bottom:
                            VStack(spacing: 0) {
                                drawingSurface
                                    .frame(width: drawingSize.width, height: drawingSize.height)
                                    .zIndex(0)
                                controlsContent
                                    .frame(height: controlsSize.height)
                                    .zIndex(3)
                            }
                            .frame(width: proxy.size.width, height: proxy.size.height)

                        case .left:
                            HStack(spacing: 0) {
                                controlsContent
                                    .frame(width: controlsSize.width)
                                    .zIndex(3)
                                drawingSurface
                                    .frame(width: drawingSize.width, height: drawingSize.height)
                                    .zIndex(0)
                            }
                            .frame(width: proxy.size.width, height: proxy.size.height)

                        case .right:
                            HStack(spacing: 0) {
                                drawingSurface
                                    .frame(width: drawingSize.width, height: drawingSize.height)
                                    .zIndex(0)
                                controlsContent
                                    .frame(width: controlsSize.width)
                                    .zIndex(3)
                            }
                            .frame(width: proxy.size.width, height: proxy.size.height)
                        }
                    }
                }
            }

            if connection.state != .connected {
                // Only the card itself is interactive; taps beside it (especially on
                // the control deck/options button) must fall through.
                GuidedConnectionView(connection: connection)
                    .padding(24)
                    .zIndex(2)
            }

            // Mini deck for vertical layouts (left/right) - centered above main deck
            if (controlsPosition == .left || controlsPosition == .right) && showsControls && miniDeckModel.showsMiniDeck {
                MiniDeckView(
                    connection: connection,
                    model: miniDeckModel,
                    showsOptionsPopover: $showsOptionsPopover,
                    targetApp: $targetApp,
                    isFullscreen: $isFullscreen,
                    showsControls: $showsControls
                )
                    .zIndex(4)
            }
        }
        .preferredColorScheme(.dark)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .ignoresSafeArea(.container, edges: .bottom)
        .persistentSystemOverlays(.hidden)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func layoutSizes(for size: CGSize) -> (drawingSize: CGSize, controlsSize: CGSize) {

        switch controlsPosition {
        case .top, .bottom:
            // Vertical layout: controls take height, drawing takes remaining height
            let drawingHeight = drawingSurfaceHeight(in: size)
            let controlsHeight = max(size.height - drawingHeight, minimumControlsHeight)
            return (
                drawingSize: CGSize(width: size.width, height: drawingHeight),
                controlsSize: CGSize(width: size.width, height: controlsHeight)
            )

        case .left, .right:
            // Horizontal layout: controls take width, drawing takes remaining width
            let controlsWidth: CGFloat = minimumControlsWidth + drawingOuterPadding * 2
            let drawingWidth = max(size.width - controlsWidth, 0)
            let drawingHeight = drawingSurfaceHeight(in: CGSize(width: drawingWidth, height: size.height))
            return (
                drawingSize: CGSize(width: drawingWidth, height: drawingHeight),
                controlsSize: CGSize(width: controlsWidth, height: size.height)
            )
        }
    }

    private var controlsContent: some View {
        ControlDeckView(
            connection: connection,
            showsControls: $showsControls,
            controlsPosition: $controlsPosition,
            isFullscreen: $isFullscreen,
            showsOptionsPopover: $showsOptionsPopover
        )
        .padding(.horizontal, drawingOuterPadding)
    }

    private var drawingSurface: some View {
        GeometryReader { proxy in
            let isDisplayMode = connection.deviceMode == .graphicsDisplay
            // One rectangle for both modes: the video is stretched into the same
            // tablet-shaped area the pen reports across, so the stroke stays under the
            // pen tip no matter what shape the computer's screen has.
            let contentRect = SurfaceGeometry.contentRect(
                in: CGRect(origin: .zero, size: proxy.size),
                aspectRatio: SurfaceGeometry.defaultAspectRatio
            )

            ZStack {
                Color.black

                if isDisplayMode {
                    DisplaySurfaceView(feed: connection.displayFeed, size: contentRect.size)
                        .position(x: contentRect.midX, y: contentRect.midY)
                }

                PencilCaptureRepresentable(
                    connection: connection,
                    controlsPosition: controlsPosition,
                    reservesControlDeckSpace: false,
                    isDisplayMode: isDisplayMode
                )
            }
            .background(Color.black)
        }
        .frame(maxWidth: .infinity)
    }

    private func drawingSurfaceHeight(in size: CGSize) -> CGFloat {
        let activeWidth = max(size.width - drawingOuterPadding * 2, 0)
        let idealHeight = activeWidth / drawingAspectRatio + drawingOuterPadding * 2
        let maximumHeight = max(size.height - minimumControlsHeight, 0)
        return min(idealHeight, maximumHeight)
    }
}

private struct GuidedConnectionView: View {
    @ObservedObject var connection: TabletConnection

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.system(size: 17))
                        .foregroundStyle(.white.opacity(0.72))
                }
                Spacer()
            }

            serverList

            if !connection.detail.isEmpty {
                Text(connection.detail)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if connection.mode != .wifi && (connection.state == .waiting || connection.state == .failed || connection.state == .searching) {
                Text(connection.usbSetupHint)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Button(L("Retry")) {
                    connection.retrySelectedServer()
                }
                .buttonStyle(.bordered)

                if connection.selectedServerID != nil {
                    Button(L("Choose another computer")) {
                        connection.forgetSelectedServer()
                    }
                    .buttonStyle(.bordered)
                }
                Spacer()
            }
        }
        .padding(24)
        .frame(maxWidth: 620)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
    }

    private var title: String {
        switch connection.state {
        case .waiting:
            L("Open InkWand on your computer")
        case .searching:
            L("Choose your computer")
        case .connecting:
            L("Connecting...")
        case .pairing:
            L("Approve on your computer")
        case .authenticating:
            L("Checking this computer...")
        case .connected:
            L("Ready to draw")
        case .failed:
            L("Needs attention")
        }
    }

    private var subtitle: String {
        if connection.state == .pairing {
            L("InkWand Server is showing a request. Accept it on your computer to authorize this iPad.")
        } else if connection.mode == .usb && connection.discoveredServers.isEmpty {
            L("Connect the iPad via USB and run iproxy on the computer. The server connects automatically.")
        } else if connection.discoveredServers.isEmpty {
            L("Make sure your iPad and computer are on the same Wi-Fi network, then keep InkWand Server open.")
        } else {
            L("Tap the computer you want to use with this iPad.")
        }
    }

    private var serverList: some View {
        VStack(spacing: 10) {
            if connection.discoveredServers.isEmpty {
                if connection.mode == .usb {
                    VStack(spacing: 10) {
                        Text("Waiting for InkWand Server over USB …")
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    .frame(maxWidth: .infinity, minHeight: 140)
                } else {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text(L("Looking for InkWand Server..."))
                            .foregroundStyle(.white.opacity(0.72))
                    }
                    .frame(maxWidth: .infinity, minHeight: 140)
                }
            } else {
                ForEach(connection.discoveredServers) { server in
                    Button {
                        connection.connectToServer(server)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "desktopcomputer")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(.cyan)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(server.name)
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(serverStatus(server))
                                    .font(.system(size: 14))
                                    .foregroundStyle(.white.opacity(0.68))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        .padding(14)
                        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func serverStatus(_ server: ServerAdvertisement) -> String {
        if connection.isTrusted(server) {
            L("Already authorized")
        } else {
            L("Tap to request access")
        }
    }
}

struct FullscreenDisplayView: View {
    @ObservedObject var connection: TabletConnection
    let onExitFullscreen: () -> Void

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black
                if let image = connection.displayFeed.image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "rectangle.on.rectangle")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.35))
                        Text(L("Waiting for image..."))
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.white.opacity(0.62))
                            .multilineTextAlignment(.center)
                    }
                    .padding(24)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .background(Color.black)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                // Double-tap to exit fullscreen
                onExitFullscreen()
            }
        }
        .persistentSystemOverlays(.hidden)
        .ignoresSafeArea()
    }
}

struct MiniDeckView: View {
    @ObservedObject var connection: TabletConnection
    @ObservedObject var model: MiniDeckModel
    @Binding var showsOptionsPopover: Bool
    @Binding var targetApp: TargetApp
    @Binding var isFullscreen: Bool
    @Binding var showsControls: Bool

    var body: some View {
        GeometryReader { proxy in
            let deckWidth: CGFloat = 220
            let x: CGFloat = (proxy.size.width - deckWidth) / 2
            let y: CGFloat = 16

            HStack(spacing: 16) {
                // Pressure readout
                ReadoutPanel(
                    title: "PRESSURE",
                    value: "\(Int((connection.lastPressure * 100).rounded()))%",
                    footnote: "TILT \(Int(connection.lastTiltDegrees.rounded()))°",
                    progress: connection.lastPressure
                )
                .frame(width: 76)
                .padding(.leading, 8)

                // Options button - opens popover directly on the button
                Button {
                    showsOptionsPopover = true
                } label: {
                    StatusOptionsModule(
                        color: connection.state == .connected ? .green : .orange,
                        stateText: connection.state.rawValue,
                        transport: connection.activeTransportLabel
                    )
                }
                .buttonStyle(.plain)
                .padding(.trailing, 8)
                .popover(isPresented: $showsOptionsPopover, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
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
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(width: deckWidth, height: 70)
            .inkWandGlass(cornerRadius: 24)
            .position(x: x + deckWidth / 2, y: y + 35)
            .zIndex(5)
        }
        .onAppear {
            model.showsMiniDeck = true
        }
    }
}

#Preview {
    ContentView()
}
