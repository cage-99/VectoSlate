import Foundation
import XCTest
@testable import InkWandCore

final class DisplayProtocolTests: XCTestCase {
    // MARK: - Wire format

    func testDisplayFrameRoundTripsThroughJSONLines() throws {
        let jpeg = Data((0 ..< 4096).map { UInt8($0 % 251) })
        let frame = DisplayFrame(
            sequence: 42,
            width: 1600,
            height: 1200,
            capturedAt: 1234.5,
            jpeg: jpeg
        )

        let line = try JSONLineCodec.encode(.displayFrame(frame))
        XCTAssertEqual(line.last, 0x0A)
        XCTAssertEqual(try JSONLineCodec.decodeLine(line), .displayFrame(frame))
    }

    func testDisplayControlRoundTrips() throws {
        let control = DisplayControl(action: .start, maxWidth: 1280, maxHeight: 960, framesPerSecond: 20, quality: 0.6)
        let line = try JSONLineCodec.encode(.displayControl(control))
        XCTAssertEqual(try JSONLineCodec.decodeLine(line), .displayControl(control))
    }

    func testDisplayStatusRoundTrips() throws {
        let status = DisplayStatus(
            streaming: true,
            sourceX: 10,
            sourceY: 20,
            sourceWidth: 1920,
            sourceHeight: 1080,
            message: "Krita canvas"
        )
        let line = try JSONLineCodec.encode(.displayStatus(status))
        XCTAssertEqual(try JSONLineCodec.decodeLine(line), .displayStatus(status))
    }

    func testDisplayControlDecodesPartialPayloadWithDefaults() throws {
        let json = #"{"action":"stop"}"#
        let control = try JSONDecoder().decode(DisplayControl.self, from: Data(json.utf8))
        XCTAssertEqual(control.action, .stop)
        XCTAssertEqual(control.framesPerSecond, 15)
        XCTAssertEqual(control.maxWidth, 1600)
        XCTAssertEqual(control.quality, 0.55)
    }

    // MARK: - Hello compatibility

    func testHelloDefaultsToGraphicsTabletWhenModeIsMissing() throws {
        let legacy = #"{"protocolVersion":3,"canvasWidth":1147,"canvasHeight":645,"deviceName":"iPad"}"#
        let hello = try JSONDecoder().decode(TabletHello.self, from: Data(legacy.utf8))
        XCTAssertEqual(hello.mode, .graphicsTablet)
    }

    func testHelloCarriesDisplayMode() throws {
        let hello = TabletHello(
            protocolVersion: inkWandProtocolVersion,
            canvasWidth: 1147,
            canvasHeight: 645,
            deviceName: "iPad",
            mode: .graphicsDisplay
        )
        let data = try JSONEncoder().encode(hello)
        XCTAssertEqual(try JSONDecoder().decode(TabletHello.self, from: data), hello)
        XCTAssertEqual(hello.mode, .graphicsDisplay)
    }

    // MARK: - Security

    func testDisplayMessagesAreEncryptedOnWire() {
        XCTAssertTrue(InkMessage.displayControl(.stopControl).shouldEncryptOnWire)
        XCTAssertTrue(InkMessage.displayFrame(
            DisplayFrame(sequence: 0, width: 1, height: 1, capturedAt: 0, jpeg: Data())
        ).shouldEncryptOnWire)
        XCTAssertTrue(InkMessage.displayStatus(DisplayStatus(streaming: false)).shouldEncryptOnWire)
    }

    func testModeTitles() {
        XCTAssertEqual(DeviceMode.graphicsTablet.title, "Grafiktablet")
        XCTAssertEqual(DeviceMode.graphicsDisplay.title, "Grafikscreen")
    }
}
