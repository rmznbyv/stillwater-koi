# Stillwater Koi

An interactive koi pond for Apple silicon Macs. Move the pointer to send ripples across the water, click to feed the fish, or let the pond run behind your desktop icons as an animated wallpaper.

![Stillwater Koi in the Sakura Garden theme](assets/pond-preview.jpg)

## Build and run on macOS

The app was verified on an Apple M2 running macOS 27.0. Intel Macs and older macOS versions have yet to be verified.

From the repository root, with [Rust 1.85 or later](https://rustup.rs/) and [Homebrew](https://brew.sh/) installed:

```sh
xcode-select --install   # Skip if the Command Line Tools are already installed
brew install raylib
export RAYLIB_LIB="$(brew --prefix raylib)/lib"
./scripts/package-macos.sh
open "dist/Stillwater Koi.app"
```

Wait for the Command Line Tools installer to finish before building. The build links raylib statically and expects `libraylib.a` in `RAYLIB_LIB`. The tested raylib version is 6.2. The script creates and ad-hoc signs a local app bundle. For a quick development launch, run `cargo run --release --locked`.

The first launch opens Sakura Garden in the Cinematic style with five fish, offline weather, and muted audio.

## Controls

| Input | Action |
| --- | --- |
| **Tab** or **H** | Toggle settings. Drag the panel by its header to move it. |
| **Pointer movement** or **left click** | Create ripples. A click also drops food. |
| **A** / **S** | Cycle through art styles or seasons. |
| **N** / **R** | Toggle moonlight or switch between clear and wet weather. |
| **M** | Toggle audio between muted and 50%. |
| **Space** | Pause or resume the simulation. |
| **F** | Toggle full screen. |
| **W** or **⌘D** | Toggle wallpaper mode. Use **Koi ↗** in the macOS menu bar to restore the window. |
| **Esc** | Close settings if open. Press again to quit. |

The settings panel offers seven themes and seven art styles, including Japanese Ink, Watercolor, and Pixel Art. Choose 1–30 fish, adjust the water, sunlight, wind, and ambience, or set a 30, 60, or 120 FPS target. The simulation uses a 60 Hz physics step. The day-night cycle runs in 96 seconds by default and can follow the Mac’s clock instead.

Dynamic weather works offline. Selecting **Baku · Open-Meteo** requests precipitation and wind for fixed Baku coordinates every 15 minutes and falls back to the offline cycle if the request fails. The app uses no device location. Settings and pond progress are saved locally. [Open-Meteo API documentation](https://open-meteo.com/en/docs)

## Memory and performance

| Measurement | Result |
| --- | --- |
| Peak resident RAM (RSS) | **105.4 MiB** |
| macOS peak memory footprint | **121.4 MiB** |
| Average rendering rate during the smoke run | **55.9 FPS** |

These figures come from one 240-frame release smoke test on an Apple M2 Mac with 16 GiB of unified memory and macOS 27.0. The test exercises multiple styles, up to 30 fish, wallpaper mode, and a muted audio stream. The two memory figures come from different macOS accounting metrics and should be read independently. Resolution, selected settings, and workload can change the result.

To repeat the measurement after building the app:

```sh
/usr/bin/time -l "dist/Stillwater Koi.app/Contents/MacOS/stillwater-koi" --smoke 240
```

## Windows and Linux

The full app currently runs on macOS. Its renderer uses Apple Metal, and its window, settings panel, and wallpaper mode use macOS APIs. Native Windows and Linux builds would need a cross-platform renderer such as wgpu, a window and settings layer, and separate desktop integration for each platform. [Apple Metal documentation](https://developer.apple.com/documentation/metal)

- **Use a Mac remotely.** Build and launch the app on an Apple silicon Mac, then connect to that Mac with a remote desktop client from Windows or Linux. The pond renders on the Mac.
- **Run the simulation tests locally.** With Rust and its platform linker installed, run the commands below from the repository root. They exercise the fish simulation without the window, audio, or graphics stack.

On Windows (PowerShell):

```powershell
rustc --edition=2024 --test src/pond.rs -o pond-tests.exe
.\pond-tests.exe
```

On Linux:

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
