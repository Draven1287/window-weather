# Window Weather

Snowfall, evening rain, northern lights, and strings of fairy lights for your desktop. Native Mac and Windows overlays let clicks reach the app underneath. Linux users can open the offline browser edition in a tab or full-screen window.

## Download version 1.0.0

| Edition | Download | Installation |
| --- | --- | --- |
| Mac | [Universal DMG](https://github.com/Draven1287/window-weather/releases/download/v1.0.0/WindowWeather-1.0.0-Mac-Universal.dmg) | Open the image, drag Window Weather to Applications, and open the app. The cloud in the menu bar reopens the controls or quits the app. |
| Windows | [Windows installer](https://github.com/Draven1287/window-weather/releases/download/v1.0.0/WindowWeather-1.0.0-Windows-Setup.exe) | Run setup, then open Window Weather from Start. Minimize the controls to keep the weather running. Close the window to quit. Uninstall through Windows Settings. |
| Browser | [Offline HTML file](https://github.com/Draven1287/window-weather/releases/download/v1.0.0/WindowWeather-Browser.html) | Download and open the file in a modern browser. Hide controls for an uninterrupted view. Effects appear inside the page. |

## Scene controls

- **Follow daylight** plays northern lights before 6 a.m., snow until noon, rain until 6 p.m., then fairy lights. It uses the computer’s local clock and works offline.
- **Keep the center clear for reading** reserves the middle of each display for text while the weather moves around it.
- **Gentle motion** slows every scene and reduces particle count and animation updates. **Pause effects** clears the overlay and stops its animation timer.
- **Set 25-minute timer** automatically pauses the scene after a focus session. Cancel the timer or resume the weather from the controls.

Scene, reading, and motion preferences are stored on the device. The desktop apps do not require an account, network access, or a location permission.

## Compatibility and verification

The Mac executable contains Intel x86-64 (deployment target macOS 10.13) and Apple silicon ARM64 (macOS 11+). The Windows installer selects among native x86, x64, and ARM64 builds targeting Windows 10 and 11 where the architecture is supported. Model year alone does not determine compatibility. The Mac app has an ad-hoc signature and has not been notarized. The Windows installer is unsigned. Operating-system security checks can prompt or block first launch.

The 1.0.0 build was launched from its mounted DMG on an Apple silicon Mac running macOS 27.3. Checks covered 1,440 shared-renderer configurations, the native Mac controls and timer expiry, browser controls and preference persistence in Chrome, and the contents and architectures of the Windows installer. Physical Windows installation, Intel Mac execution, older OS versions, and Linux browser behavior remain unverified.

## Build and test

On macOS with Xcode Command Line Tools, run `./scripts/build-mac.sh`. For Windows, place LLVM-MinGW and NSIS 3 on PATH and run `./scripts/build-windows.sh` in Bash. Build outputs go to `dist/`. The browser edition is self-contained in `docs/index.html`.

Run the renderer tests with `cc -std=c11 tests/scene.c -lm -o /tmp/weather-scenes && /tmp/weather-scenes`. Node 22+ and Chrome can run `node tests/browser.mjs`; set the CHROME environment variable to choose the executable. Launch the Mac app executable with `--self-test` to exercise its normal panel, overlay windows and timer with isolated preferences.
