import SwiftUI

extension Comparable {
    func clamped(to limits: ClosedRange<Self>) -> Self {
        min(max(self, limits.lowerBound), limits.upperBound)
    }
}

enum RelativeInputEvent {
    case increment
    case decrement
}

struct HorizontalRelativeInputControl: View {
    var width: CGFloat = 128
    var height: CGFloat = 28
    var stepDistance: CGFloat = 18
    var title: String = ""
    var accessibilityLabel: String = "Relative input"
    var accessibilityHint: String = "Drag horizontally to adjust."
    let onEvent: (RelativeInputEvent) -> Void

    @State private var residualDrag: CGFloat = 0
    @State private var lastDragTranslation: CGFloat = 0
    @State private var tickPhase: CGFloat = 0
    @State private var isDragging = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let cornerRadius = min(size.height / 2, 18)
            let tickSpacing = max(stepDistance, 12)
            let labelWidth = min(max(size.width * 0.26, 68), 84)
            let trackWidth = max(size.width - labelWidth - 10, 44)

            ZStack {
                wheelBase(cornerRadius: cornerRadius)

                HStack(spacing: 4) {
                    labelContent
                        .padding(.leading, 8)
                        .frame(width: labelWidth, alignment: .leading)

                    Capsule()
                        .fill(.white.opacity(0.08))
                        .frame(width: 1, height: max(size.height - 14, 8))

                    ZStack {
                        tickTexture(size: CGSize(width: trackWidth, height: size.height), tickSpacing: tickSpacing)
                        centerGuide(size: CGSize(width: trackWidth, height: size.height))
                        stepIndicators
                    }
                    .frame(width: trackWidth, height: size.height)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(isDragging ? 1.018 : 1)
            .animation(.bouncy(duration: 0.22, extraBounce: 0.28), value: isDragging)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragChanged(value, tickSpacing: tickSpacing)
                    }
                    .onEnded { _ in
                        dragEnded()
                    }
            )
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint(accessibilityHint)
        }
        .frame(width: width, height: height)
    }

    private var labelContent: some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.78))
            .lineLimit(1)
            .minimumScaleFactor(0.76)
            .accessibilityHidden(true)
    }

    private func wheelBase(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.clear)
            .inkWandGlass(
                cornerRadius: cornerRadius,
                tint: isDragging ? .cyan.opacity(0.12) : nil,
                interactive: true
            )
            .animation(.snappy(duration: 0.12), value: isDragging)
    }

    private func tickTexture(size: CGSize, tickSpacing: CGFloat) -> some View {
        let patternPeriod = tickSpacing * 3
        let tickCount = max(Int(ceil((size.width + patternPeriod * 2) / tickSpacing)), 12)
        let baseOffset = wrappedPhase(tickPhase, period: patternPeriod) - patternPeriod

        return ZStack {
            ForEach(0..<tickCount, id: \.self) { index in
                let isMajor = index % 3 == 0

                Capsule()
                    .fill(isMajor ? .white.opacity(0.24) : .white.opacity(0.10))
                    .frame(width: isMajor ? 1.3 : 0.8, height: isMajor ? size.height * 0.46 : size.height * 0.26)
                    .position(
                        x: baseOffset + CGFloat(index) * tickSpacing,
                        y: size.height / 2
                    )
            }
        }
    }

    private func centerGuide(size: CGSize) -> some View {
        Capsule()
            .fill(.cyan.opacity(isDragging ? 0.92 : 0.76))
            .frame(width: 1.6, height: size.height * 0.48)
            .shadow(color: .cyan.opacity(isDragging ? 0.26 : 0.12), radius: 2)
            .animation(.snappy(duration: 0.12), value: isDragging)
    }

    private var stepIndicators: some View {
        HStack {
            Image(systemName: "chevron.left")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.28))
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.28))
        }
        .padding(.horizontal, 8)
    }

    private func dragChanged(_ value: DragGesture.Value, tickSpacing: CGFloat) {
        isDragging = true

        let delta = value.translation.width - lastDragTranslation
        lastDragTranslation = value.translation.width
        residualDrag += delta
        tickPhase += delta

        while residualDrag >= stepDistance {
            residualDrag -= stepDistance
            emit(.increment)
        }

        while residualDrag <= -stepDistance {
            residualDrag += stepDistance
            emit(.decrement)
        }

        tickPhase = wrappedPhase(tickPhase, period: tickSpacing * 3)
    }

    private func dragEnded() {
        isDragging = false
        residualDrag = 0
        lastDragTranslation = 0
    }

    private func emit(_ event: RelativeInputEvent) {
        onEvent(event)
    }

    private func wrappedPhase(_ value: CGFloat, period: CGFloat) -> CGFloat {
        guard period > 0 else { return 0 }
        let remainder = value.truncatingRemainder(dividingBy: period)
        return remainder >= 0 ? remainder : remainder + period
    }
}

struct VerticalRelativeInputControl: View {
    var width: CGFloat = 28
    var height: CGFloat = 128
    var stepDistance: CGFloat = 18
    var title: String = ""
    var accessibilityLabel: String = "Relative input"
    var accessibilityHint: String = "Drag vertically to adjust."
    let onEvent: (RelativeInputEvent) -> Void

    @State private var residualDrag: CGFloat = 0
    @State private var lastDragTranslation: CGFloat = 0
    @State private var tickPhase: CGFloat = 0
    @State private var isDragging = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let cornerRadius = min(size.width / 2, 18)
            let tickSpacing = max(stepDistance, 12)
            let labelHeight = min(max(size.height * 0.26, 28), 36)
            let trackHeight = max(size.height - labelHeight - 10, 44)

            ZStack {
                wheelBase(cornerRadius: cornerRadius)

                VStack(spacing: 4) {
                    ZStack {
                        tickTexture(size: CGSize(width: size.width, height: trackHeight), tickSpacing: tickSpacing)
                        centerGuide(size: CGSize(width: size.width, height: trackHeight))
                        stepIndicators
                    }
                    .frame(width: size.width, height: trackHeight)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))

                    Capsule()
                        .fill(.white.opacity(0.08))
                        .frame(width: max(size.width - 14, 8), height: 1)

                    labelContent
                        .frame(width: labelHeight, alignment: .trailing)
                        .padding(.trailing, 8)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .scaleEffect(isDragging ? 1.018 : 1)
            .animation(.bouncy(duration: 0.22, extraBounce: 0.28), value: isDragging)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        dragChanged(value, tickSpacing: tickSpacing)
                    }
                    .onEnded { _ in
                        dragEnded()
                    }
            )
            .accessibilityLabel(accessibilityLabel)
            .accessibilityHint(accessibilityHint)
        }
        .frame(width: width, height: height)
    }

    private var labelContent: some View {
        Text(title)
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.78))
            .lineLimit(1)
            .minimumScaleFactor(0.76)
            .accessibilityHidden(true)
    }

    private func wheelBase(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.clear)
            .inkWandGlass(
                cornerRadius: cornerRadius,
                tint: isDragging ? .cyan.opacity(0.12) : nil,
                interactive: true
            )
            .animation(.snappy(duration: 0.12), value: isDragging)
    }

    private func tickTexture(size: CGSize, tickSpacing: CGFloat) -> some View {
        let patternPeriod = tickSpacing * 3
        let tickCount = max(Int(ceil((size.height + patternPeriod * 2) / tickSpacing)), 12)
        let baseOffset = wrappedPhase(tickPhase, period: patternPeriod) - patternPeriod

        return ZStack {
            ForEach(0..<tickCount, id: \.self) { index in
                let isMajor = index % 3 == 0

                Capsule()
                    .fill(isMajor ? .white.opacity(0.24) : .white.opacity(0.10))
                    .frame(width: isMajor ? size.width * 0.46 : size.width * 0.26, height: isMajor ? 1.3 : 0.8)
                    .position(
                        x: size.width / 2,
                        y: baseOffset + CGFloat(index) * tickSpacing
                    )
            }
        }
    }

    private func centerGuide(size: CGSize) -> some View {
        Capsule()
            .fill(.cyan.opacity(isDragging ? 0.92 : 0.76))
            .frame(width: size.width * 0.48, height: 1.6)
            .shadow(color: .cyan.opacity(isDragging ? 0.26 : 0.12), radius: 2)
            .animation(.snappy(duration: 0.12), value: isDragging)
    }

    private var stepIndicators: some View {
        VStack {
            Image(systemName: "chevron.up")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.28))
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.28))
        }
        .padding(.vertical, 8)
    }

    private func dragChanged(_ value: DragGesture.Value, tickSpacing: CGFloat) {
        isDragging = true

        let delta = value.translation.height - lastDragTranslation
        lastDragTranslation = value.translation.height
        residualDrag += delta
        tickPhase += delta

        while residualDrag >= stepDistance {
            residualDrag -= stepDistance
            emit(.increment)
        }

        while residualDrag <= -stepDistance {
            residualDrag += stepDistance
            emit(.decrement)
        }

        tickPhase = wrappedPhase(tickPhase, period: tickSpacing * 3)
    }

    private func dragEnded() {
        isDragging = false
        residualDrag = 0
        lastDragTranslation = 0
    }

    private func emit(_ event: RelativeInputEvent) {
        onEvent(event)
    }

    private func wrappedPhase(_ value: CGFloat, period: CGFloat) -> CGFloat {
        guard period > 0 else { return 0 }
        let remainder = value.truncatingRemainder(dividingBy: period)
        return remainder >= 0 ? remainder : remainder + period
    }
}

struct CircularDialControl: View {
    var size: CGFloat = 80
    var title: String = ""
    var onIncrement: (() -> Void)? = nil
    var onDecrement: (() -> Void)? = nil

    @State private var progressValue: Double = 0.5
    @State private var dragStartAngle: Angle = .zero
    @State private var isDragging = false

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.78))
                .lineLimit(1)

            ZStack {
                // Background track
                Circle()
                    .stroke(.white.opacity(0.12), lineWidth: 6)

                // Progress arc
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [.cyan.opacity(0.9), .cyan.opacity(0.5), .blue.opacity(0.7)]),
                            center: .center,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(270)
                        ),
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.snappy(duration: 0.15), value: progressValue)

                // Center indicator
                Circle()
                    .fill(.white.opacity(0.9))
                    .frame(width: 12, height: 12)
                    .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                    .overlay(
                        Circle()
                            .stroke(.cyan.opacity(0.6), lineWidth: 2)
                    )

                // Value label
                Text(String(format: "%.0f%%", progressValue * 100))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .scaleEffect(isDragging ? 1.05 : 1.0)
            .animation(.bouncy(duration: 0.2, extraBounce: 0.2), value: isDragging)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            dragStartAngle = angleFromPoint(gesture.location, in: size)
                        }
                        let currentAngle = angleFromPoint(gesture.location, in: size)
                        let delta = currentAngle.degrees - dragStartAngle.degrees
                        let normalizedDelta = (delta + 180).truncatingRemainder(dividingBy: 360) - 180
                        let stepValue = normalizedDelta / 360.0
                        let newValue = (progressValue + stepValue).clamped(to: 0...1)
                        progressValue = (newValue / 0.01).rounded() * 0.01
                        dragStartAngle = currentAngle
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
            .accessibilityLabel(title)
            .accessibilityValue("\(Int(progressValue * 100))%")
        }
    }

    var progress: CGFloat {
        CGFloat(progressValue)
    }

    func angleFromPoint(_ point: CGPoint, in size: CGFloat) -> Angle {
        let center = CGPoint(x: size / 2, y: size / 2)
        let dx = point.x - center.x
        let dy = point.y - center.y
        return Angle(radians: atan2(dy, dx))
    }
}

#Preview("Relative input") {
    VStack(spacing: 12) {
        HorizontalRelativeInputControl(
            width: 320,
            height: 34,
            title: L("Brush size")
        ) { _ in }

        HorizontalRelativeInputControl(
            width: 320,
            height: 34,
            title: L("Opacity level")
        ) { _ in }
    }
    .padding()
    .background(Color.black)
    .preferredColorScheme(.dark)
}
