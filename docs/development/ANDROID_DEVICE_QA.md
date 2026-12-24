# Android and Desktop Device QA Matrix

**Build under test:** Godot 4.8, GL Compatibility, manually exported **Android Debug** preset  
**APK:** `build/android/dankyanz-debug.apk` (debug-signed; not a store-release build)  
**Required device classes:** narrow Android phone under 390 dp logical width, standard Android phone, desktop landscape viewport

Export the APK locally from Godot 4.8 using **Project → Export → Android Debug**. The preset is defined in `export_presets.cfg`. GitHub Actions is validation-only and does not generate or upload platform builds. CI cannot validate touch feel, sensor orientation, safe areas, install behavior or sustained frame pacing. Complete this matrix on physical hardware before publishing a release.

## Device inventory

Record this for every device:

| Field | Value |
|---|---|
| Device model | |
| Android version / API level | |
| Logical viewport width × height (dp) | |
| Physical resolution / density | |
| Display cutout / rounded corners | |
| Refresh rate | |
| APK commit SHA | |
| Renderer / driver | |
| Tester / date | |

## Acceptance matrix

| Area | Narrow phone (<390 dp) | Standard Android phone | Desktop landscape |
|---|---|---|---|
| Install and first launch | Install manually exported APK, cold launch, no crash or missing resources | Same | Launch manually exported desktop build |
| Layout and safe area | Toolbar, radial controls, dialogs, timeline stay inside cutouts and system bars | Same | Workspace reflows without clipped controls |
| Orientation changes | Rotate both directions; controls reflow and canvas input stays aligned | Same | Resize between portrait-like and landscape aspect ratios |
| Canvas input | Tap-to-dot, fast continuous strokes, long strokes, erase, undo/redo | Same | Mouse draw, drag, erase, undo/redo |
| Timeline | Horizontal frame scroll and vertical layer scroll are independent; drawing does not steal scroll gestures | Same | Wheel/trackpad scrolling and drag selection |
| Slot and layer lists | Scroll to first/last item; tapping a row does not accidentally scroll or select another row | Same | Scrollbar and wheel behavior |
| Radial controls | Press, drag across sectors, release, cancel outside; no wrong-sector activation | Same | Mouse radial selection and dismissal |
| Popup / OptionButton | Open, choose, dismiss, reopen; popup is not clipped or delayed | Same | Mouse and keyboard selection |
| Accelerometer tilt | Calibrate neutral, steer left/right, release to neutral, test drift and device rotation | Same | Tilt control reports unavailable and touch/keyboard remain usable |
| Save / reload | Edit, background app, resume, force-close, relaunch; verify project and undo state | Same | Save, close, reopen |
| Export | Export JSON, PNG frames, spritesheet; verify files open and dimensions are correct | Same | Same |
| Playtest performance | Dense bullets, enemies, boss effects; record frame pacing and memory after 10 minutes | Same | Dense playtest at landscape resolution |
| Lifecycle | Lock/unlock, app switch, incoming interruption, return to editor | Same | Minimize/restore and resize |

## Pass criteria

- No crash, script error, missing asset, or corrupted save.
- Canvas coordinates remain aligned after orientation changes.
- Timeline/layer/slot scrolling does not trigger unintended drawing or selection.
- Fast strokes and dot taps remain responsive without unbounded undo growth or frame-time spikes.
- Radial and popup controls select the intended item consistently.
- Accelerometer calibration is stable; neutral drift does not move the ship outside the deadzone.
- JSON/PNG/spritesheet exports reopen and match the source dimensions/content.
- Playtest remains usable under dense bullet patterns; record measured frame time rather than relying on subjective smoothness.

## Evidence and defect reports

For each failure, attach a short screen recording and record:
1. Device inventory fields above and APK commit SHA.
2. Exact steps, expected result, and actual result.
3. Whether the issue reproduces after a cold launch.
4. A Godot logcat excerpt (`adb logcat`) if a crash or engine error occurs.

Do not mark a device class passed based only on GitHub Actions validation. Release readiness requires all three columns to have recorded results.
