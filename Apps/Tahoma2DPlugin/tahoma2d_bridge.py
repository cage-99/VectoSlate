"""Loopback listener that turns InkWand pad actions into Tahoma2D keys.

Tahoma2D has no Python/D-Bus plugin API, so this external Python bridge
speaks the InkWand JSON protocol on TCP and drives Tahoma2D via xdotool
or wtype key injection on the Tahoma2D window.

Protocol: one JSON object per line, UTF-8, then the connection closes.
  {"action":"undo"}      -> Ctrl+Z
  {"action":"redo"}      -> Ctrl+Y
  {"action":"brushSmaller"} -> u   (decrease brush size)
  {"action":"brushLarger"}  -> i   (increase brush size)
  {"action":"opacityLower"} -> not available
  {"action":"opacityHigher"} -> not available
  {"action":"tool","tool":"pen"}    -> B (switch to Brush/Pen tool)
  {"action":"tool","tool":"eraser"} -> E (switch to Eraser tool)
"""

import json
import os
import subprocess
import sys
import time

HOST = "127.0.0.1"
DEFAULT_PORT = 24820
PORT_ENV = "INKWAND_TAHOMA2D_BRIDGE_PORT"

# Pad action -> key(s) sent to Tahoma2D via xdotool / wtype.
PAD_ACTIONS = {
    "undo": ["ctrl+z"],
    "redo": ["ctrl+y"],
    "brushSmaller": ["u"],   # decrease max brush thickness (U key)
    "brushLarger": ["i"],    # increase max brush thickness (I key)
    "opacityLower": None,    # not available as shortcut in Tahoma2D
    "opacityHigher": None,   # not available as shortcut in Tahoma2D
}

# Tool name -> key(s).
TOOL_KEYS = {
    "pen": ["b"],      # switch to Brush tool
    "eraser": ["e"],   # switch to Eraser tool
}


def log_path():
    state = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    return os.path.join(state, "inkwand", "tahoma2d-bridge.log")


def log(message):
    try:
        path = log_path()
        os.makedirs(os.path.dirname(path), exist_ok=True)
        stamp = time.strftime("%Y-%m-%dT%H:%M:%S")
        with open(path, "a", encoding="utf-8") as handle:
            handle.write("{} {}\n".format(stamp, message))
    except OSError:
        pass


def _configured_port():
    raw = os.environ.get(PORT_ENV)
    if not raw:
        return DEFAULT_PORT
    try:
        return int(raw)
    except ValueError:
        log("ignoring invalid {}={!r}".format(PORT_ENV, raw))
        return DEFAULT_PORT


def find_tahoma2d_window():
    """Return a window id we can try sending keys to, or None if not found."""
    try:
        result = subprocess.run(
            ["xdotool", "search", "--name", "Tahoma2D"],
            capture_output=True, text=True, check=True,
        )
    except (FileNotFoundError, subprocess.CalledProcessError):
        return None
    ids = [line for line in result.stdout.splitlines() if line.strip()]
    if not ids:
        return None
    return ids[0]


def send_keys(keys):
    """Send a key sequence to the Tahoma2D window.

    Tries xdotool first (X11/XWayland), then wtype (native Wayland).
    Falls back to whichever works.
    """
    if not keys:
        return
    flat = "+".join(keys)

    # 1. Try xdotool (X11 / XWayland)
    try:
        subprocess.run(
            ["xdotool", "key", flat],
            check=True,
            capture_output=True, text=True,
        )
        log("xdotool sent keys: {}".format(flat))
        return
    except Exception as exc1:
        log("xdotool failed for {}: {}".format(keys, exc1))

    # 2. Try wtype (native Wayland)
    try:
        subprocess.run(
            ["wtype", flat],
            check=True,
            capture_output=True, text=True,
        )
        log("wtype sent keys: {}".format(flat))
        return
    except Exception as exc2:
        log("wtype failed for {}: {}".format(keys, exc2))

    log("failed to send keys {}: xdotool and wtype both errored".format(keys))


def handle_action(action_obj):
    action = action_obj.get("action")

    if action in PAD_ACTIONS:
        keys = PAD_ACTIONS[action]
        send_keys(keys)
        log("action {} -> {}".format(action, keys))
        return

    if action == "tool":
        tool = action_obj.get("tool")
        if tool in TOOL_KEYS:
            keys = TOOL_KEYS[tool]
            send_keys(keys)
            log("tool {} -> {}".format(tool, keys))
            return
        log("unknown tool: {}".format(tool))
        return

    log("unknown action: {}".format(action))


def run_server():
    import socket

    port = _configured_port()
    server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.bind((HOST, port))
    server.listen(1)
    log("listening on {}:{}".format(HOST, port))

    try:
        while True:
            conn, _ = server.accept()
            try:
                data = b""
                while True:
                    chunk = conn.recv(4096)
                    if not chunk:
                        break
                    data += chunk
                    if b"\n" in data:
                        break
                line = data.decode("utf-8", errors="replace").strip()
                if not line:
                    continue
                try:
                    obj = json.loads(line)
                except json.JSONDecodeError as exc:
                    log("invalid json: {} ({})".format(line[:80], exc))
                    continue
                handle_action(obj)
            finally:
                conn.close()
    except KeyboardInterrupt:
        pass
    finally:
        server.close()


if __name__ == "__main__":
    run_server()