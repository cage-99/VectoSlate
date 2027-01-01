# Implementation Plan: InkWand Features

## Feature 1: Fullscreen Mode for Graphics Tablet

### Files to modify:
- `/home/kage/Schreibtisch/Projects/InkWand/Apps/iPad/VectoSlate/App/ContentView.swift`
- `/home/kage/Schreibtisch/Projects/InkWand/InkWandCore/Sources/InkWandCore/Support/Autostart.swift` (potentially)

### Changes needed:
- Add a `@State private var isFullscreen = false` property to ContentView
- When `deviceMode == .graphicsDisplay` and `isFullscreen` is true:
  - Hide the control deck (controlsContent)
  - Make the display take over the entire screen
  - Set touch area to full screen
- Add a toggle button in the UI to enter/exit fullscreen mode when in graphics display mode
- The fullscreen mode should work on both iPad (SwiftUI) and Linux (GTK) platforms

### SwiftUI layout implications:
- Use `geometryReader` to detect screen size
- When fullscreen, set the drawing surface to fill the entire screen
- Hide controlsContent VStack
- Keep the pencil capture representable fullscreen
- Add escape mechanism (e.g., tap corner or keyboard shortcut) to exit fullscreen

---

## Feature 2: Deck Customization with Side Positioning

### Files to modify:
1. `/home/kage/Schreibtisch/Projects/InkWand/Apps/iPad/VectoSlate/Controls/ControlsPosition.swift`
2. `/home/kage/Schreibtisch/Projects/InkWand/Apps/iPad/VectoSlate/App/ContentView.swift`
3. `/home/kage/Schreibtisch/Projects/InkWand/Apps/iPad/VectoSlate/Controls/ControlDeckView.swift`
4. `/home/kage/Schreibtisch/Projects/InkWand/Apps/iPad/VectoSlate/Controls/ControlDeckComponents.swift` (ControlOptionsPanel)
5. `/home/kage/Schreibtisch/Projects/InkWand/Apps/iPad/VectoSlate/Controls/HorizontalRelativeInputControl.swift` (if needed)

### Changes needed:

#### 2.1 ControlsPosition.swift - Add left/right cases
Add `.left` and `.right` cases to the `ControlsPosition` enum:
- Add `case left = "Left"` and `case right = "Right"` 
- Add localized titles: `L("Deck at left")` and `L("Deck at right")`
- Add symbol names: `"rectangle.topleft.inset.filled"` and `"rectangle.topright.inset.filled"` (or appropriate symbols)
- Add alignment: `.leading` for left, `.trailing` for right
- The `localizedTitle` and `symbolName` computed properties need new switch cases
- The `alignment` property needs `.leading` and `.trailing` cases

#### 2.2 ContentView.swift - Support left/right positioning
- The existing VStack layout needs to handle left/right positions
- Need to use HStack for left/right positions instead of VStack
- Update the geometry reader logic to compute drawingHeight and controlsHeight appropriately
- For left position: controls on left, drawing on right
- For right position: controls on right, drawing on left
- The `controlsContent` already passes `controlsPosition: $controlsPosition` to ControlDeckView

#### 2.3 ControlDeckView.swift - Support left/right alignment
- The control deck currently always aligns to `.trailing` (right side)
- Need to make the alignment conditional based on `controlsPosition`:
  - `.top`: `.trailing` (current behavior, at top)
  - `.bottom`: `.leading` (at bottom, left-aligned)
  - `.left`: `.leading` (on left side)
  - `.right`: `.trailing` (on right side)
- The `deckWidth` calculation needs adjustment for side positions
- The `frame(width: deckWidth, alignment: .trailing)` needs to use the correct alignment
- The `.frame(maxWidth: .infinity, alignment: .trailing)` on the outer container may need to change

#### 2.4 ControlDeckComponents.swift - ControlOptionsPanel
- The Position picker already uses `controlsPosition` and supports all cases
- No changes needed if the picker already shows all Cases

#### 2.5 HorizontalRelativeInputControl.swift
- Check if any adjustments needed for left/right positioning

### SwiftUI layout implications:
- For `.top`: VStack with controls on top, drawing below (current)
- For `.bottom`: VStack with drawing on top, controls below
- For `.left`: HStack with controls on left, drawing on right
- For `.right`: HStack with drawing on left, controls on right
- Need to compute widths differently for horizontal vs vertical layout
- The minimumControlsHeight and drawingAspectRatio calculations may need adjustment

---

## Feature 3: Server Autostart Setting

### Files to modify:
- `/home/kage/Schreibtisch/Projects/InkWand/Apps/Server/Sources/InkWandServer/App/ServerSettingsView.swift` - Already has StartupSection
- `/home/kage/Schreibtisch/Projects/InkWand/InkWandCore/Sources/InkWandCore/Support/Autostart.swift` - Already has AutostartManager

### Changes needed:
- The StartupSection already exists with `autostartEnabled` binding and `setAutostart` function
- Verify the binding correctly reads/writes the autostate
- The `appState.autostartEnabled` is already connected to the UI toggle
- Need to ensure the `setAutostart` function properly calls `AutostartManager.enable()` or `AutostartManager.disable()`
- The autostart setting should persist across launches

### What already exists:
- `ServerSettingsContentView` has `StartupSection(autostartEnabled: Binding, setAutostart: setAutostart, openFirewall: openFirewall)` at line 73-80
- `SetAutostart` is passed from `ServerSettingsView` at line 28
- `SetAutostart` type is `(Bool) -> Void` 

### Changes needed:
- In the server app, wire up the `setAutostart` callback to actually call `AutostartManager.enable()` or `AutostartManager.disable()`
- The `InkWandServerApp.swift` or `ServerAppState` needs to connect the callback
- Currently the `setAutostart` is passed through but may not be connected to actual autostart functionality

---

## Feature 4: UI Toggle for Server Startup

### Files to modify:
- `/home/kage/Schreibtisch/Projects/InkWand/Apps/Server/Sources/InkWandServer/App/ServerSettingsView.swift`
- `/home/kage/Schreibtisch/Projects/InkWand/InkWandCore/Sources/InkWandCore/Support/Autostart.swift`

### Changes needed:
- The StartupSection already has a toggle for `autostartEnabled`
- This should control whether the UI opens when server starts or runs as background process only
- When `autostartEnabled` is true:
  - Server starts automatically on launch
  - UI may open automatically or run in background
- When `autostartEnabled` is false:
  - Server requires manual start
  - UI may need to be opened explicitly

### Implementation:
- The `autostartEnabled` Bool binding already exists in `ServerAppState`
- Need to connect this to actual server startup behavior
- When autostart is enabled, the server should start automatically when the app launches
- When disabled, the server stays stopped until manually started
- The UI should reflect the current server state based on this setting

---

## Feature 5: USB and WiFi Transfer Optimizations

### Files to modify:
1. `/home/kage/Schreibtisch/Projects/InkWand/Apps/Server/Sources/InkWandServer/Display/DisplayStreamer.swift`
2. `/home/kage/Schreibtisch/Projects/InkWand/Apps/Server/Sources/InkWandServer/Transport/TabletClient.swift`
3. `/home/kage/Schreibtisch/Projects/InkWand/Apps/Server/Sources/InkWandServer/Display/DisplayProfile.swift`
4. `/home/kage/Schreibtisch/Projects/InkWand/Apps/Server/Sources/InkWandServer/Display/DisplayCapture.swift`

### Changes needed:

#### 5.1 DisplayStreamer.swift optimizations:
- The streamer already has adaptation logic (`adjustProfileIfNeeded`) that degrades quality/FPS when link falls short
- Consider reducing the `regionRefreshInterval` from 5s to lower for faster region updates
- The `fillPipeline` uses `profile.captureSlots` - could increase for WiFi, keep low for USB
- The `scheduleNext` interval is `1.0 / normalizedFPS(profile.framesPerSecond)` - already tuned
- Consider adding a "high quality" mode that forces higher quality even at lower FPS

#### 5.2 TabletClient.swift optimizations:
- Already has `setLowLatency(fd)` with `TCP_NODELAY` option - good for low latency
- The `enqueueDisplayFrame` already drops old frames and keeps only the newest - good for performance
- Consider adding priority input handling so stylus events bypass video frame queue
- The `maxPendingMessageBytes = 1 MB` limit is good to prevent buffer bloat

#### 5.3 DisplayProfile.swift optimizations:
- USB profile: `maxWidth: 1600, maxHeight: 1200, fps: 45, quality: 0.50, captureSlots: 4`
- WiFi profile: `maxWidth: 1600, maxHeight: 1200, fps: 30, quality: 0.60, captureSlots: 2`
- Consider adding a high-quality WiFi profile: `quality: 0.80, fps: 30` 
- Consider adding a low-latency USB profile: `quality: 0.40, fps: 60` (if bandwidth allows)
- The `degraded()` function already steps down quality first, then FPS - good approach

#### 5.4 DisplayCapture.swift
- Check if there are any optimizations needed for frame capture

### Specific optimization suggestions:
1. **WiFi: Increase quality to 0.80** while keeping FPS at 30 for better visual quality
2. **USB: Consider quality 0.40 at 60 fps** if the iproxy tunnel can handle it
3. **Add a "Performance Mode"** that reduces capture slots and quality for very low-latency scenarios
4. **Reduce region refresh interval** from 5s to 2-3s for faster adaptation
5. **Add profile presets** that users can select: "Quality First", "Balanced", "Low Latency"

### Transport layer notes:
- USB uses `iproxy/usbmuxd` with ~5 MB/s measured throughput
- WiFi performance depends on network conditions
- TCP_NODELAY is already set on the socket for low latency
- Display frames are droppable (only newest matters) - good design
- Control messages (status, input) must arrive reliably
