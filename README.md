# Stillwater Koi

**An interactive koi pond and live wallpaper for Apple silicon Macs.** Move your pointer to send ripples across the water, click to feed the fish, drag to explore the pond, or let the pond swim behind your desktop icons.

**[Download v5.0.0 DMG for macOS · Apple silicon](https://github.com/rmznbyv/stillwater-koi/releases/download/v5.0.0/Stillwater-Koi-v5.0.0-macOS-arm64.dmg)** · [Release notes and SHA-256 checksum](https://github.com/rmznbyv/stillwater-koi/releases/tag/v5.0.0)

![Koi and lily pads rendered in green, cyan, and amber ASCII characters](assets/ascii-pro.png)

*ASCII Pro rendering in the Emerald Forest theme. Press **A** to cycle through styles.*

[Build for macOS](#build-and-run-on-macos) · [Controls](#controls) · [Memory and performance](#memory-and-performance) · [Windows and Linux](#windows-and-linux)

## Make the pond your own

- **Seven art styles.** Choose Cinematic, ASCII Pro, Pixel Art, Japanese Ink, Watercolor, Neon, or Minimal Zen.
- **Seven garden themes.** Explore Sakura Garden, Emerald Forest, Moonlight, Autumn Kyoto, Winter Silence, Cyber Zen, and Bioluminescence. Themes set the season and lighting, and you can change the art style independently.
- **Continuous 2D to 3D camera.** Shift-drag from the classic top view down through the water. The koi flex along the same simulated spine in both views, with banking turns and head-first dives.
- **A living pond.** Keep up to 30 fish, tune the water, sun, and wind, and turn on procedural ambience. The day-night cycle can follow your Mac’s clock.
- **Window, full screen, or wallpaper.** Press **W** to move the pond behind your desktop icons, then click **Koi ↗** in the menu bar to bring it back.

## See the pond in motion

![Silent twelve-second preview of koi swimming as the pond switches through six art styles](assets/pond-demo.webp)

*Cinematic, ASCII Pro, Pixel Art, Japanese Ink, Watercolor, and Neon in the same pond.*

## Install on macOS

1. Download the [Apple silicon DMG](https://github.com/rmznbyv/stillwater-koi/releases/download/v4.0.0/Stillwater-Koi-v4.0.0-macOS-arm64.dmg) and open it.
2. Drag **Stillwater Koi.app** onto the **Applications** shortcut and wait for the copy to finish.
3. Eject the disk image in Finder and open **Stillwater Koi** from **Applications**. Press **Tab** to open settings.

The DMG includes everything needed to run the app. Rust, Homebrew, and Xcode are only needed when building from source.

The release targets Apple silicon and was tested on an Apple M2 running macOS 27.0. The app uses an ad-hoc signature. The release lacks Apple notarization, so macOS may show a warning on first launch. [Apple’s guidance for opening downloaded apps](https://support.apple.com/en-us/102445)

## Build and run on macOS

Install Rust 1.85 or later, Homebrew, and the Xcode Command Line Tools. Run `xcode-select --install` if the Command Line Tools are missing, then let the installer finish. [Rust](https://rustup.rs/) · [Homebrew](https://brew.sh/)

```sh
git clone https://github.com/rmznbyv/stillwater-koi.git
cd stillwater-koi
brew install raylib
export RAYLIB_LIB="$(brew --prefix raylib)/lib"
./scripts/package-macos.sh
open "dist/Stillwater Koi.app"
```

The packaging script builds and ad-hoc signs `dist/Stillwater Koi.app`. It expects `libraylib.a` in `RAYLIB_LIB` and was tested with raylib 6.2. For a quick development launch, run `cargo run --release --locked`.

On first launch, you’ll see Sakura Garden in Cinematic style with five fish, offline weather, and muted audio. Press **Tab** to open settings.

## Controls

| Input | Action |
| --- | --- |
| **Tab** or **H** | Toggle settings. Drag the panel by its header to move it. |
| **Pointer movement** or **left click** | Create ripples. A click also drops food. |
| **Left drag** | Pan across the pond in window or full-screen mode. Explore in any direction and return to the same foliage. |
| **Shift + left drag** | Drag up to tilt the pond and dive, down to return to the top view, or sideways to orbit. Release to hold the current angle. |
| **A** | Cycle through art styles. |
| **S** | Cycle through seasons. |
| **N** | Toggle moonlight. |
| **R** | Switch between clear and wet weather. |
| **M** | Toggle audio between muted and 50%. |
| **Space** | Pause or resume the simulation. |
| **F** | Toggle full screen. |
| **W** or **⌘ + D** | Toggle wallpaper mode. Use **Koi ↗** in the macOS menu bar to restore the window. |
| **Esc** | Close settings if open. Press again to quit. |

## Weather and saved settings

Dynamic weather runs offline by default. The optional **Baku · Open-Meteo** setting fetches precipitation and wind for fixed coordinates in Baku every 15 minutes and falls back to the offline cycle if a request fails. The app never requests device location. Settings and pond progress are saved locally. [Open-Meteo API documentation](https://open-meteo.com/en/docs)

## Memory and performance

| Measurement | Result |
| --- | --- |
| Peak resident RAM (RSS) | **105.4 MiB** |
| macOS peak memory footprint | **121.4 MiB** |
| Average rendering rate during the smoke run | **55.9 FPS** |

Measured in a 240-frame release smoke test on an Apple M2 with 16 GiB of unified memory and macOS 27.0. The run exercised multiple styles, up to 30 fish, wallpaper mode, and muted audio. RSS and peak footprint are separate macOS memory metrics. Results vary with resolution and settings.

The renderer offers 30, 60, and 120 FPS targets. The simulation runs at a fixed 60 Hz physics step. To reproduce the measurement, build the app and run:

```sh
/usr/bin/time -l "dist/Stillwater Koi.app/Contents/MacOS/stillwater-koi" --smoke 240
```

## Windows and Linux

A native Windows or Linux port would need to replace the Apple Metal renderer and the macOS window, settings, and wallpaper integrations. To use the graphical app from either platform today, launch it on an Apple silicon Mac and connect with a remote desktop client. [Apple Metal documentation](https://developer.apple.com/documentation/metal)

You can run the Rust simulation tests directly on either system with Rust 1.85 or later and a platform linker. Run them from the repository root.

**Windows (PowerShell)**

```powershell
rustc --edition=2024 --test src/pond.rs -o pond-tests.exe
.\pond-tests.exe
```

**Linux**

```sh
rustc --edition=2024 --test src/pond.rs -o /tmp/stillwater-koi-pond-tests
/tmp/stillwater-koi-pond-tests
```

## Development

| File | Responsibility |
| --- | --- |
| `src/pond.rs` | Fish behavior, plants, food, and forces applied to the water |
| `src/garden.metal` | Ripple propagation, refraction, shading, and art styles |
| `src/renderer.h` | Metal pipelines, textures, and frame submission |
| `src/desktop.m` | AppKit window and panel, desktop mode, preferences, and weather |
| `src/main.rs` | Fixed-step simulation and application loop |
| `src/audio.rs` | Procedural ambience through raylib audio |

```sh
cargo test --locked
cargo clippy --locked --all-targets -- -D warnings
cargo run --release --locked -- --smoke 240
```

For offline capture on a Metal-capable Mac, `--raw 30 12 0` advances the simulation by 12 seconds and writes 30 frames of the first style to standard output. `--demo 420` writes a scripted preview. Both modes emit raw 1250 × 900 RGBA frames at a 30 FPS simulation cadence.

## Third-party notice

The [raylib license](raylib-LICENSE.txt) covers the bundled raylib audio dependency. The project source has no separate license specified.

## Publish a release

Push a version tag of the form `vMAJOR.MINOR.PATCH`. The macOS release workflow runs the tests and Clippy on an Apple silicon runner, then publishes the drag-and-drop DMG and its SHA-256 checksum to GitHub Releases.

```sh
git tag v5.0.1
git push origin v5.0.1
```

Run **macOS release** manually from the **Actions** tab to test packaging. A manual run stores the DMG and checksum as workflow artifacts without publishing a release.
