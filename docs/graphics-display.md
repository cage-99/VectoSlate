# Graphics display mode

This document describes the `graphicsDisplay` ("Grafikscreen") mode contract used by the iPad app, the desktop server, and the Krita plugin. It is intentionally protocol/contract focused so the server and iPad implementations can evolve independently on their branches.

## Overview

`graphicsTablet` (original mode) forwards Apple Pencil input to the computer and draws in Krita. The iPad is a blank input surface.

`graphicsDisplay` ("Grafikscreen") keeps the same input path and adds a live view of the computer canvas back to the iPad. The computer captures the Krita canvas region, encodes JPEG frames, and streams them to the iPad over the existing encrypted InkWand session. The iPad draws the frames under the stylus so the pen lands on the pixels Krita renders.

## Protocol

Protocol version: **3** (`inkWandProtocolVersion = 3`, `Packages/InkWandCore/Sources/InkWandCore/Protocol/ProtocolVersion.swift`).

The display types live in `Packages/InkWandCore/Sources/InkWandCore/Protocol/Display.swift` and are carried as `InkMessage` cases in `InkMessage.swift`.

### Messages

| Direction | `InkMessage` case | Payload | Purpose |
| --- | --- | --- | --- |
| iPad → computer | `.displayControl(DisplayControl)` | `action`, `maxWidth`, `maxHeight`, `framesPerSecond`, `quality` | Start, update, or stop the video feed. |
| computer → iPad | `.displayFrame(DisplayFrame)` | `sequence`, `width`, `height`, `capturedAt`, `jpeg` | One MJPEG-style frame (a single JPEG image). |
| computer → iPad | `.displayStatus(DisplayStatus)` | `streaming`, `sourceX/Y/Width/Height`, `message?` | Explains current feed state / why nothing arrives. |

`DeviceMode` selects the behavior:

- `graphicsTablet` (`"tablet"`, title `Grafiktablet`) — input only.
- `graphicsDisplay` (`"display"`, title `Grafikscreen`) — input + live canvas feed.

`TabletHello.mode` carries the selected mode. Older clients that do not send `mode` default to `graphicsTablet`.

### `DisplayControl`

```json
{"action":"start","maxWidth":1600,"maxHeight":1200,"framesPerSecond":15,"quality":0.55}
```

- `action`: `"start" | "update" | "stop"`.
- `maxWidth` / `maxHeight`: upper bounds for the streamed frame size in pixels.
- `framesPerSecond`: target capture rate (default 15).
- `quality`: JPEG quality in `0...1` (default 0.55).

`DisplayControl.stopControl` is `{action:"stop", maxWidth:0, maxHeight:0, framesPerSecond:0, quality:0}`.

### `DisplayFrame`

```json
{"sequence":42,"width":1600,"height":900,"capturedAt":773000000.123,"jpeg":"<base64 data>"}
```

- `sequence`: monotonic frame counter (`UInt64`).
- `width` / `height`: pixel size of the encoded frame.
- `capturedAt`: capture time as seconds since 2001-01-01 (Foundation reference date).
- `jpeg`: JPEG bytes (encoded as JSON data by Swift `Codable`).

### `DisplayStatus`

```json
{"streaming":true,"sourceX":0,"sourceY":0,"sourceWidth":1920,"sourceHeight":1080,"message":null}
```

Sent when the mode changes and whenever streaming starts or fails. The iPad should surface `message` when `streaming` is false so an empty/black display is explained.

## Capture architecture

1. iPad selects `Grafikscreen` and sends `.displayControl(action:start, ...)`.
2. Server resolves the Krita canvas region. The Krita plugin can report canvas geometry over the local bridge socket (`127.0.0.1:24819` by default) with a one-line JSON request:
   ```json
   {"action":"canvasGeometry"}
   ```
   Expected one-line JSON response:
   ```json
   {"x":0,"y":0,"width":1920,"height":1080}
   ```
   All four fields are integers (screen/canvas region coordinates; `width`/`height` > 0).
3. Server captures that region repeatedly:
   - Linux/Wayland/Hyprland: `grim -g "x,y wxh" -t jpeg -q <quality> -` / temp file.
   - Linux/X11 (planned): `ffmpeg` capture path.
   - Windows: not implemented yet.
4. Server sends each encoded frame as `.displayFrame` over the existing encrypted JSON-line session (same secure channel as input messages).
5. On stop/mode change, server sends `.displayControl` handling result / `.displayStatus(streaming:false, ...)` and stops capture.

The capture loop is MJPEG (independent JPEG frames). There is no inter-frame codec, no hardware decode requirement, and no separate media socket.

## Coordinate mapping

- The streamed frame represents the **Krita canvas region** (the pixels the user is drawing on), not the whole desktop.
- `TabletHello.canvasWidth` / `canvasHeight` remain the iPad's active canvas size in canvas pixels and continue to define stylus/touch mapping. The server maps incoming pencil/touch coordinates from the iPad canvas space into the target canvas/input space as before.
- `DisplayFrame.width` / `height` describe the encoded frame's pixel size. The iPad scales the frame to its display while preserving the aspect mapping used for input, so stylus position and displayed pixels stay aligned.
- `DisplayStatus.sourceX/Y/Width/Height` report the captured source region in screen coordinates for diagnostics.

## Environment requirements

- Linux/Wayland/Hyprland capture path: `hyprctl` (to locate Krita window) and `grim` (to capture JPEG frames).
- Linux/X11 capture path (planned): `ffmpeg`.
- Krita plugin installed and enabled (`Apps/KritaPlugin/install.sh`), listening on `127.0.0.1:24819` (or `INKWAND_KRITA_BRIDGE_PORT`).
- Use `Apps/Server/scripts/display-check.sh` to verify capture prerequisites and print a ready-to-use `grim` geometry.

## Failure modes and log lines

Look for these signals when diagnosing graphics-display mode:

| Symptom | Where to look | What to look for |
| --- | --- | --- |
| Grafikscreen stays black | iPad UI status | `DisplayStatus.streaming == false` with a `message` explaining the failure (e.g. capture source not found). |
| Krita window not found | `display-check.sh` / server logs | `Krita window: not found via hyprctl`; server status message indicating canvas/window geometry unavailable. |
| `grim` missing or failing | `display-check.sh` | `ERROR: neither 'grim' nor 'ffmpeg' is installed` or `Capture: FAILED (...)` with stderr. Run `grim -g "x,y wxh" -t jpeg -q 80 /tmp/test.jpg` manually. |
| Krita plugin not reachable | `~/.local/state/inkwand/krita-bridge.log` | Missing `listening on 127.0.0.1:24819` after Krita restart; server falls back / reports geometry unavailable. |
| Bridge geometry request/response mismatch | Krita bridge log / server logs | Bad/unknown action lines in bridge log; malformed JSON errors. Geometry response must be one JSON line with integer `x,y,width,height`. |
| Choppy stream | server/iPad logs, network | Lower `framesPerSecond` / `quality` in `DisplayControl`; prefer USB (`iproxy`) over Wi-Fi. Default target is 15 fps JPEG. |
| Mode resets after restart | iPad local state | Persistence key is `inkwand.deviceMode`; missing/failed restore falls back to `graphicsTablet`. |
| Protocol mismatch | server logs | `protocolVersion` incompatibility (server expects version 3). Old clients that omit `TabletHello.mode` are treated as `graphicsTablet`. |

## Limitations

- MJPEG over the existing encrypted JSON-line session: simple and robust, but not bandwidth-efficient.
- Default target is 15 fps; latency depends on capture time, encode size, Wi-Fi/USB throughput, and iPad decode/draw.
- No hardware video decoding/encoding pipeline; frames are independent JPEGs.
- Linux/Wayland (Hyprland + `grim`) is the first implemented capture path. X11/ffmpeg and Windows capture are not implemented yet.
- The feature is only active while the iPad is in `Grafikscreen` mode and the server is receiving `DisplayControl` start/update requests.
