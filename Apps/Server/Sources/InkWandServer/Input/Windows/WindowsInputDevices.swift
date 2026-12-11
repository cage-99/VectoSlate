#if os(Windows)
import Foundation
import WinSDK
import InkWandCore

final class WindowsPenInputDevice: PenInputDevice {
    var isTouchActive: Bool { isDown }
    let keepsToolInProximityAfterLift = false

    private let maxX: Int32
    private let maxY: Int32
    private let maxPressure: Int32
    private var isDown = false
    private var lastEvent: MappedPenEvent?

    init(maxX: Int32, maxY: Int32, maxPressure: Int32) {
        self.maxX = max(1, maxX)
        self.maxY = max(1, maxY)
        self.maxPressure = max(1, maxPressure)
    }

    func emitDownOrMove(_ event: MappedPenEvent) throws {
        lastEvent = event
        moveTo(event)
        if event.isTouching, !isDown {
            sendMouse(flags: MOUSEEVENTF_LEFTDOWN)
            isDown = true
        } else if !event.isTouching, isDown {
            sendMouse(flags: MOUSEEVENTF_LEFTUP)
            isDown = false
        }
    }

    @discardableResult
    func release(timestamp: UInt64) throws -> Bool {
        let wasActive = isDown || lastEvent != nil
        if isDown {
            sendMouse(flags: MOUSEEVENTF_LEFTUP)
        }
        isDown = false
        lastEvent = nil
        return wasActive
    }

    func switchTool(to tool: PencilTool, timestamp: UInt64) throws {
        // No dedicated Windows tablet-tool channel in this backend.
    }

    func releaseIfStale(minimumAge: TimeInterval, timestamp: UInt64) throws -> Bool {
        return false
    }

    func releaseHover(timestamp: UInt64) throws -> Bool {
        let hadHover = lastEvent != nil && !isDown
        lastEvent = nil
        return hadHover
    }

    func liftTouch(tool: PencilTool, timestamp: UInt64) throws {
        if isDown {
            sendMouse(flags: MOUSEEVENTF_LEFTUP)
            isDown = false
        }
        if var lastEvent {
            lastEvent.isTouching = false
            lastEvent.pressure = 0
            self.lastEvent = lastEvent
        }
    }

    func destroy() {
        _ = try? release(timestamp: 0)
    }

    private func moveTo(_ event: MappedPenEvent) {
        let screenW = max(1, Int(GetSystemMetrics(SM_CXSCREEN)) - 1)
        let screenH = max(1, Int(GetSystemMetrics(SM_CYSCREEN)) - 1)
        let nx = min(max(Double(event.x) / Double(maxX), 0), 1)
        let ny = min(max(Double(event.y) / Double(maxY), 0), 1)
        let x = Int32((nx * Double(screenW) * 65535.0 / Double(screenW)).rounded())
        let y = Int32((ny * Double(screenH) * 65535.0 / Double(screenH)).rounded())
        var input = INPUT()
        input.type = DWORD(INPUT_MOUSE)
        input.mi.dx = LONG(x)
        input.mi.dy = LONG(y)
        input.mi.dwFlags = DWORD(bitPattern: MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE)
        input.mi.mouseData = 0
        input.mi.dwExtraInfo = 0
        input.mi.time = 0
        _ = SendInput(1, &input, Int32(MemoryLayout<INPUT>.size))
    }

    private func sendMouse(flags: Int32) {
        var input = INPUT()
        input.type = DWORD(INPUT_MOUSE)
        input.mi.dx = 0
        input.mi.dy = 0
        input.mi.dwFlags = DWORD(bitPattern: flags)
        input.mi.mouseData = 0
        input.mi.dwExtraInfo = 0
        input.mi.time = 0
        _ = SendInput(1, &input, Int32(MemoryLayout<INPUT>.size))
    }
}

final class WindowsTouchInputDevice: TouchInputDevice {
    let shouldReleasePenBeforeTouchInput = false
    let shouldProcessTouchInput = false
    func emitFrame(_ samples: [TouchSample]) throws {}
    func release(timestamp: UInt64) throws {}
    func destroy() {}
}

final class WindowsPadDevice: PadInputDevice {
    private var isPanning = false

    func emit(_ action: PadAction) throws {
        switch action {
        case .undo:
            tapCombo(vk: 0x5A, ctrl: true) // Ctrl+Z
        case .redo:
            tapCombo(vk: 0x59, ctrl: true) // Ctrl+Y
        case .brushSmaller:
            tapKey(0xDB) // '['
        case .brushLarger:
            tapKey(0xDD) // ']'
        case .opacityLower:
            tapKey(0x37) // '7' (common in art apps varies; simple fallback)
        case .opacityHigher:
            tapKey(0x38) // '8'
        case .panBegan:
            guard !isPanning else { return }
            isPanning = true
            keyDown(0x20) // Space
        case .panEnded:
            guard isPanning else { return }
            isPanning = false
            keyUp(0x20)
        }
    }

    func release() throws {
        if isPanning {
            keyUp(0x20)
            isPanning = false
        }
    }

    func destroy() { try? release() }

    private func tapCombo(vk: UInt16, ctrl: Bool = false, shift: Bool = false) {
        if ctrl { keyDown(0x11) }
        if shift { keyDown(0x10) }
        tapKey(vk)
        if shift { keyUp(0x10) }
        if ctrl { keyUp(0x11) }
    }

    private func tapKey(_ vk: UInt16) {
        keyDown(vk)
        keyUp(vk)
    }

    private func keyDown(_ vk: UInt16) { sendKey(vk: vk, up: false) }
    private func keyUp(_ vk: UInt16) { sendKey(vk: vk, up: true) }

    private func sendKey(vk: UInt16, up: Bool) {
        var input = INPUT()
        input.type = DWORD(INPUT_KEYBOARD)
        input.ki.wVk = WORD(vk)
        input.ki.wScan = 0
        input.ki.dwFlags = up ? DWORD(bitPattern: KEYEVENTF_KEYUP) : 0
        input.ki.time = 0
        input.ki.dwExtraInfo = 0
        _ = SendInput(1, &input, Int32(MemoryLayout<INPUT>.size))
    }
}

final class WindowsInputDeviceMapper: DesktopInputMapper {
    func mapStylusIfNeeded() {}
    func mapTouchIfNeeded() {}
}
#endif
