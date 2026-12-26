# RattleKit

**English** | [简体中文](README.zh-CN.md)

Build a native, single-window macOS app in Rattle on Apple Silicon. RattleKit uses AppKit for windows, input and text, and Core Graphics for 2D drawing. You can build the library and your app without Swift, a Rust compiler, WebView or SDL.

[OrbitPost game](https://github.com/KunPang1/RattleKit-demo/tree/main/games/OrbitPost) · [Counter example](examples/hello/src/main.rt) · [MIT license](LICENSE)

## Run the counter

Use a graphical macOS session with Apple Command Line Tools, Python 3 and the [community Rattle toolchain](https://github.com/punnerud/rattle-mpe/releases/tag/rattle-native-aarch64-macos-2026-12-23c) with its full standard library. We tested on Apple Silicon with macOS 27.4 and toolchain version 2026-12-23c.

If `rattle-mac` is outside your `PATH`, set `RATTLE_MAC` to its absolute path. You can also point `RATTLE_MAC` at `rattle/tools/rattle-mac/build.sh` from the matching source tree and set `RATTLE_BIN` to the absolute path of the installed compiler.

```sh
git clone https://github.com/KunPang1/RattleKit.git
cd RattleKit
bin/test
open build/Hello.app
```

Click the button or press Space to increment the counter. Press Esc to quit. The test also builds a [drawing probe](tests/check.rt), captures its first frame in `build/probe.png` through AppKit and checks geometry, color handling, invalid window sizes and linked dependencies.

## Use RattleKit in another project

Place your project next to the RattleKit checkout. Save this as `src/main.rt` in your project.

```rust
#![dialect(Rust)]
#![targets("aarch64-macos")]
use rattlekit::{App, Canvas, Event, Window, pt, rect, run};

struct Hello {}
impl App for Hello {
    fn event(&mut self, _event: Event) {}
    fn draw(&self, c: &mut Canvas) {
        c.fill(rect(0.0, 0.0, 480.0, 280.0), 0.0, 0x171e3c);
        c.text("Hello, Mac", pt(240.0, 140.0), 24.0, 0x77f6db);
    }
}
fn main() -> u8 {
    run(Window::new("Hello", 480.0, 280.0), &mut Hello {})
}
```

Run these commands from your project root.

```sh
../RattleKit/bin/build src/main.rt build/Hello
../RattleKit/bin/app build/Hello build/Hello.app local.example.hello
open build/Hello.app
```

`bin/build` compiles your app and the library as separate Rattle crates and creates a `.rk` directory beside the output. Keep spaces out of the entry file name. To link an extra object file, set `RK_OBJECT` to its absolute path. The packager takes the app name from the bundle filename and accepts an optional `.icns` path as its last argument. It applies a local ad hoc signature without notarization.

For an existing `.crates` project, add `rattlekit path/to/RattleKit/src/lib.rt std`, include `rattlekit` in your app's dependencies, prepend the library's `bin` directory to `PATH` and set `CC=rk-link` before calling `rattle-mac`. See [bin/build](bin/build) and [bin/rk-link](bin/rk-link).

## Windows and events

- Implement `event` and `draw` on [App](src/window.rt). Call `run` once on the main thread. `Window::new` sets the logical size. Set `resizable` to `false` to disable resizing. Resizing preserves the aspect ratio and maps pointer positions back to the logical canvas.
- Coordinates start at the top left and increase downward along the y-axis. `Resize` reports the actual content size in points. `Down`, `Drag`, `Up` and `Move` carry logical coordinates. `Key` reports the macOS hardware key code, Shift state and repeat flag. Space is 49 and Esc is 53.
- `Tick` reports monotonic seconds since launch before each batch of input. The default `frame_rate` of 0 redraws on events. Return 1–240 for animation. Input also requests a redraw. Return `true` from `finished` to quit.
- Use `snapshot(window, &mut app, "example.png")` in place of `run` to save the first frame in a graphical session. Initialize once per process. Exit codes are 0 for success, 2 for invalid dimensions or thread, 3 for view registration failure, 4 for window creation failure and 5 for image write failure.
- `play` plays a named system sound. `load_int` and `save_int` use the app's `NSUserDefaults`. Missing keys return 0. Give each app its own bundle ID.

## Canvas

Each call to `draw` records a complete frame in [Canvas](src/canvas.rt). AppKit can replay the drawing commands without borrowing your application's state.

| API | Behavior |
| --- | --- |
| `pt`, `rect`, `Rect::contains`, `Rect::center` | Construct points and rectangles, test hits and find centers. Hit tests exclude the right and bottom edges. |
| `fill`, `border`, `button` | Draw rounded rectangles, outlines and buttons. Handle clicks in your app using the same rectangle. |
| `ellipse`, `disk`, `ring`, `line`, `polygon` | Draw shapes and polylines. Use a width of 0 for a filled ellipse. |
| `gradient`, `glow`, `fade` | Draw vertical gradients and radial glows, or set opacity. Opaque colors use sRGB `0xRRGGBB`. |
| `linear_gradient(from, to, colors)` | Fill the current clip with evenly spaced colors along an axis. Endpoint colors extend outward. Identical points or fewer than two colors skip drawing. |
| `text`, `label` | Draw a single line in the system font. The final label anchor is 0 for left, 0.5 for center and 1 for right. |
| `push`, `clip`, `pop` | Translate, rotate clockwise in radians, scale or clip to a rectangle or ellipse. Pair each push or clip with one pop. |
| `clip_round(area, radius)`, `clip_polygon(points)` | Clip to a rounded rectangle or a closed polygon. Supply at least three vertices for a polygon. |

## Scope and credits

This version supports one native window and a 2D canvas. Drawn buttons lack individual accessibility nodes. Multi-window apps, input method editors and Metal rendering are outside the current scope.

Rattle compiles the app and library from `.rt` files written in its Rust dialect. The system interface uses the Objective-C runtime, the C ABI and platform support from the toolchain. The GUI build has no formal proof.

The [Objective-C bindings](src/objc.rt) and parts of the [window registration and event loop](src/window.rt) adapt code from [battle](https://github.com/midagedev/battle/tree/ea0f5a881ec3bcb64884e8881541bd3e983d556e). The packager includes the [original MIT notice](NOTICE-battle.txt) in the app resources alongside the [RattleKit MIT license](LICENSE).
