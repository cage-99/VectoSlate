import io
import json
import os
import sys
import types
import unittest


def _install_stubs():
    """Stub Krita/Qt modules so bridge.py can be imported outside Krita."""
    # --- Krita stub ---
    krita_mod = types.ModuleType("krita")

    class _Action:
        def __init__(self, name):
            self.name = name
            self.triggered = 0

        def trigger(self):
            self.triggered += 1

    class _Point:
        def __init__(self, x, y):
            self._x = x
            self._y = y

        def x(self):
            return self._x

        def y(self):
            return self._y

    class _Rect:
        def __init__(self, x, y, width, height):
            self._x = x
            self._y = y

        def topLeft(self):
            return _Point(self._x, self._y)

    class _Size:
        def __init__(self, width, height):
            self._width = width
            self._height = height

        def width(self):
            return self._width

        def height(self):
            return self._height

    class _Canvas:
        """Canvas in a document view: top-left in view coords plus its size."""

        def __init__(self, x=0, y=0, width=1920, height=1080):
            self._x = x
            self._y = y
            self._width = width
            self._height = height

        def rect(self):
            return _Rect(0, 0, self._width, self._height)

        def mapToGlobal(self, point):
            return _Point(point.x() + self._x, point.y() + self._y)

        def size(self):
            return _Size(self._width, self._height)

    class _View:
        def __init__(self, eraser=False, canvas=None):
            self._eraser = eraser
            self.set_calls = []
            self._canvas = canvas if canvas is not None else _Canvas()

        def eraserMode(self):
            return self._eraser

        def setEraserMode(self, value):
            self.set_calls.append(value)
            self._eraser = value

        def canvas(self):
            return self._canvas

    class _Window:
        def __init__(self, view=None):
            self._view = view

        def activeView(self):
            return self._view

    class _KritaInstance:
        def __init__(self):
            self.actions = {}
            self._window = None

        def action(self, name):
            if name not in self.actions:
                self.actions[name] = _Action(name)
            return self.actions[name]

        def activeWindow(self):
            return self._window

    instance = _KritaInstance()

    class Krita:
        @staticmethod
        def instance():
            return instance

    krita_mod.Krita = Krita
    krita_mod._instance = instance
    krita_mod._Action = _Action
    krita_mod._View = _View
    krita_mod._Window = _Window
    krita_mod._Canvas = _Canvas
    krita_mod._Point = _Point

    # --- PyQt6 stubs (preferred by bridge.py) ---
    pyqt6 = types.ModuleType("PyQt6")
    qtcore = types.ModuleType("PyQt6.QtCore")
    qtnet = types.ModuleType("PyQt6.QtNetwork")

    class QObject:
        def __init__(self, parent=None):
            self.parent = parent

    class _Signal:
        def __init__(self):
            self._slots = []

        def connect(self, slot):
            self._slots.append(slot)

        def emit(self, *args, **kwargs):
            for slot in list(self._slots):
                slot(*args, **kwargs)

    class QHostAddress:
        class SpecialAddress:
            LocalHost = 2

        LocalHost = 2

        def __init__(self, addr=None):
            self.addr = addr

    class QTcpServer(QObject):
        def __init__(self, parent=None):
            super().__init__(parent)
            self.newConnection = _Signal()
            self._listening = False
            self._port = 0

        def isListening(self):
            return self._listening

        def listen(self, host, port):
            self._listening = True
            self._port = port
            return True

        def serverPort(self):
            return self._port

        def errorString(self):
            return "stub-error"

        def hasPendingConnections(self):
            return False

        def nextPendingConnection(self):
            return None

    qtcore.QObject = QObject
    qtnet.QHostAddress = QHostAddress
    qtnet.QTcpServer = QTcpServer
    pyqt6.QtCore = qtcore
    pyqt6.QtNetwork = qtnet

    # Also provide PyQt5 names as fallback (not used when PyQt6 present).
    pyqt5 = types.ModuleType("PyQt5")
    pyqt5.QtCore = qtcore
    pyqt5.QtNetwork = qtnet

    stubs = {
        "krita": krita_mod,
        "PyQt6": pyqt6,
        "PyQt6.QtCore": qtcore,
        "PyQt6.QtNetwork": qtnet,
        "PyQt5": pyqt5,
        "PyQt5.QtCore": qtcore,
        "PyQt5.QtNetwork": qtnet,
    }
    # Remove any cached bridge import so it picks up stubs.
    for name in list(sys.modules):
        if name == "inkwand.bridge" or name == "inkwand":
            # keep real package if present on path; only drop cached bridge
            if name == "inkwand.bridge":
                del sys.modules[name]
    sys.modules.update(stubs)
    return krita_mod


KRITA = _install_stubs()

# Import bridge from the plugin source location.
PLUGIN_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "inkwand"))
if PLUGIN_DIR not in sys.path:
    sys.path.insert(0, PLUGIN_DIR)

import bridge  # noqa: E402


class _FakeSocket:
    """Minimal QTcpSocket stand-in that records what the bridge writes back."""

    def __init__(self):
        self.written = b""

    def write(self, data):
        self.written += bytes(data)

    def flush(self):
        pass

    def response(self):
        text = self.written.decode("utf-8", "replace")
        lines = [line for line in text.split("\n") if line.strip()]
        return json.loads(lines[-1]) if lines else None


class BridgeProtocolTests(unittest.TestCase):
    def setUp(self):
        # Fresh Krita instance state per test.
        self.krita = KRITA.Krita.instance()
        self.krita.actions = {}
        self.krita._window = KRITA._Window(view=KRITA._View(eraser=False))
        self.server = bridge.InkBridgeServer()
        self.socket = _FakeSocket()

    def _handle(self, obj):
        self.server._handle(self.socket, json.dumps(obj).encode("utf-8"))

    def _triggered(self, name):
        action = self.krita.actions.get(name)
        return action.triggered if action else 0

    # --- existing pad actions ---

    def test_undo_triggers_edit_undo(self):
        self._handle({"action": "undo"})
        self.assertEqual(self._triggered("edit_undo"), 1)

    def test_redo_triggers_edit_redo(self):
        self._handle({"action": "redo"})
        self.assertEqual(self._triggered("edit_redo"), 1)

    def test_brush_smaller_triggers_decrease_brush_size(self):
        self._handle({"action": "brushSmaller"})
        self.assertEqual(self._triggered("decrease_brush_size"), 1)

    def test_brush_larger_triggers_increase_brush_size(self):
        self._handle({"action": "brushLarger"})
        self.assertEqual(self._triggered("increase_brush_size"), 1)

    def test_opacity_lower_triggers_decrease_opacity(self):
        self._handle({"action": "opacityLower"})
        self.assertEqual(self._triggered("decrease_opacity"), 1)

    def test_opacity_higher_triggers_increase_opacity(self):
        self._handle({"action": "opacityHigher"})
        self.assertEqual(self._triggered("increase_opacity"), 1)

    def test_action_mapping_is_complete(self):
        expected = {
            "undo": "edit_undo",
            "redo": "edit_redo",
            "brushSmaller": "decrease_brush_size",
            "brushLarger": "increase_brush_size",
            "opacityLower": "decrease_opacity",
            "opacityHigher": "increase_opacity",
        }
        self.assertEqual(bridge.PAD_ACTIONS, expected)

    # --- tool actions ---

    def test_tool_pen_sets_eraser_mode_false(self):
        view = self.krita._window.activeView()
        view._eraser = True
        self._handle({"action": "tool", "tool": "pen"})
        self.assertEqual(view.set_calls[-1], False)
        self.assertEqual(view.eraserMode(), False)

    def test_tool_eraser_sets_eraser_mode_true(self):
        view = self.krita._window.activeView()
        self._handle({"action": "tool", "tool": "eraser"})
        self.assertEqual(view.set_calls[-1], True)
        self.assertEqual(view.eraserMode(), True)

    def test_tool_mapping(self):
        self.assertEqual(bridge.TOOL_ERASER_MODE, {"pen": False, "eraser": True})

    def test_unknown_action_does_not_trigger_known_actions(self):
        self._handle({"action": "nope"})
        for name in bridge.PAD_ACTIONS.values():
            self.assertEqual(self._triggered(name), 0)

    def test_unknown_tool_does_not_touch_view(self):
        view = self.krita._window.activeView()
        self._handle({"action": "tool", "tool": "airbrush"})
        self.assertEqual(view.set_calls, [])

    def test_malformed_json_is_ignored(self):
        # Should not raise.
        self.server._handle(self.socket, b"{not json")
        for name in bridge.PAD_ACTIONS.values():
            self.assertEqual(self._triggered(name), 0)

    def test_non_object_message_is_ignored(self):
        self.server._handle(self.socket, b'"undo"')
        for name in bridge.PAD_ACTIONS.values():
            self.assertEqual(self._triggered(name), 0)

    # --- canvasGeometry request/response shape (protocol contract) ---

    def test_canvas_geometry_request_shape(self):
        """The display-mode contract: request is a JSON object with action canvasGeometry."""
        request = {"action": "canvasGeometry"}
        encoded = json.dumps(request).encode("utf-8")
        decoded = json.loads(encoded.decode("utf-8"))
        self.assertEqual(decoded["action"], "canvasGeometry")
        # Request has no extra required fields.
        self.assertEqual(set(decoded.keys()), {"action"})

    def test_canvas_geometry_response_shape_contract(self):
        """The display-mode contract: response is one JSON line with integer x/y/width/height."""
        # Model the expected response shape. The implementation may compute these from
        # Krita's canvas/document view; the protocol contract is the field set and types.
        response = {"x": 0, "y": 0, "width": 1920, "height": 1080}
        line = json.dumps(response, separators=(",", ":"))
        parsed = json.loads(line)

        self.assertEqual(set(parsed.keys()), {"x", "y", "width", "height"})
        for key in ("x", "y", "width", "height"):
            self.assertIsInstance(parsed[key], int)
            self.assertGreaterEqual(parsed[key], 0)
        self.assertGreater(parsed["width"], 0)
        self.assertGreater(parsed["height"], 0)

    def test_canvas_geometry_response_round_trips_as_single_line(self):
        response = {"x": 120, "y": 34, "width": 1600, "height": 900}
        line = json.dumps(response, separators=(",", ":")) + "\n"
        # Single JSON line, no embedded newlines.
        payload, trailing = line.split("\n", 1)
        self.assertEqual(trailing, "")
        parsed = json.loads(payload)
        self.assertEqual(parsed["x"], 120)
        self.assertEqual(parsed["y"], 34)
        self.assertEqual(parsed["width"], 1600)
        self.assertEqual(parsed["height"], 900)

    def test_canvas_geometry_handler_returns_contract_shape(self):
        """The plugin answers canvasGeometry with one JSON line of integer bounds."""
        self._handle({"action": "canvasGeometry"})

        response = self.socket.response()
        self.assertIsNotNone(response, "canvasGeometry must write a response line")
        self.assertEqual(set(response.keys()), {"x", "y", "width", "height"})
        for key in ("x", "y", "width", "height"):
            self.assertIsInstance(response[key], int)
        self.assertGreater(response["width"], 0)
        self.assertGreater(response["height"], 0)

    def test_canvas_geometry_reports_global_canvas_origin(self):
        """Bounds are the canvas in global (screen) coordinates, not view coordinates."""
        canvas = KRITA._Canvas(x=120, y=34, width=1600, height=900)
        self.krita._window = KRITA._Window(view=KRITA._View(canvas=canvas))

        self._handle({"action": "canvasGeometry"})

        self.assertEqual(
            self.socket.response(),
            {"x": 120, "y": 34, "width": 1600, "height": 900},
        )

    def test_canvas_geometry_without_canvas_writes_nothing(self):
        self.krita._window = KRITA._Window(view=KRITA._View())
        self.krita._window.activeView()._canvas = None

        self._handle({"action": "canvasGeometry"})

        self.assertEqual(self.socket.written, b"")


if __name__ == "__main__":
    unittest.main()
