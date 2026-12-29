# RattleKit

**English** · [简体中文](README.zh-CN.md)

**Build native macOS apps and games in [Open Rattle](https://github.com/openrattleorg/rattle).** Draw with Core Graphics, handle AppKit events and give each window its own canvas. Runs on Apple Silicon with macOS 15 or later.

[Run the counter](#run-the-counter) · [Explore the API](#windows-and-events) · [Download demos](https://github.com/KunPang1/RattleKit-demo#downloads) · [MIT license](LICENSE)

## Run the counter

Open Terminal in the folder where you want to create **HelloMac**. You need an Apple Silicon Mac running macOS 15 or later, Apple Command Line Tools and Python 3.9+. Install [rustup](https://rustup.rs/) for the default source build. If Git is missing, run `xcode-select --install` first.

```sh
git clone --depth 1 https://github.com/KunPang1/RattleKit.git
RattleKit/bin/new HelloMac
```

Click **Click me +1** or press Space to count. Press Esc to quit. Change the greeting in `HelloMac/src/main.rt` and run `./HelloMac/run` to see your edit. The signed app is in `HelloMac/build/HelloMac.app`.

If you already trust a local installation, use `RattleKit/bin/new --quick HelloMac` in place of the second command. The launcher remembers this choice. Quick mode checks the compiler SHA-256 and works offline without Rust. You still trust the local scripts, libraries and proof cache. Use `bin/new --quick HelloMac` for an editable project. Its `./HelloMac/run` keeps using the local quick path.

Already cloned the kit? Run `bin/run` inside it to try the [counter](examples/hello/src/main.rt) without creating a project.

## Build from source and verify

By default [bin/setup](bin/setup) fetches a pinned [Open Rattle revision](https://github.com/openrattleorg/rattle/tree/87e28cb248b464167978c136681bb7fb07b39389/rattle/bootstrap/macos), builds AnTT with Cargo and uses AnTT to build the first compiler. A [small driver patch](tools/README.md#stage-0-compatibility) restores the upstream import rounds during stage 0. The compiler then builds itself. Stages 3 and 4 must match byte for byte. The first bootstrap can take hours. Subsequent runs reuse the local build under `~/.local/share/rattlekit`.

```sh
cd RattleKit
unset OPEN_RATTLE_ROOT
bin/setup --from-source
bin/verify
bin/test
```

[Full build and verification log](docs/verification/2026-12-29-arm64-macos.txt) · On 2026-12-29 UTC, an Apple Silicon Mac running macOS 27.4 built [RattleKit's pinned toolchain](https://github.com/KunPang1/RattleKit/tree/72d61b49f718ac4bb8fce5550388afbf2b145b54) from an empty default install directory with no seed compiler. Setup took 2 h 52 min. Stages 3 and 4 were byte-identical. `bin/verify` then checked all 42 logic libraries and passed both theorem and verdict in 14.6 seconds total. Local paths in the log are anonymized.

The [geometry core](verified/src/geometry.rt) proves bounds, clamping, hit tests, intersections and coordinate round trips on a grid of 1/64 point. The [event core](verified/src/main.rt) has 18 postconditions across four functions. The two loops use different subsets.

| Event loop | Proved rules used by the loop | How it handles clicks and redraws |
| --- | --- | --- |
| [Single window and panel](src/window.rt) | `double_click`, `should_draw`, `frame_rate` | A matching press and a click count of two trigger a double click on release. Input can redraw a paused window. Periodic redraws are capped at 240 FPS. |
| [Multiple windows](src/windows.rt) | `keeps_alive`, `frame_rate` | The loop forwards the native click count in `Gesture::Click` on mouse down. Queued work or a timer deadline triggers a frame. The rate is capped at 120 FPS. Click forwarding and this loop's redraw condition are outside the proof. |

Every app build runs AnTT's `theorem` and `verdict` on a snapshot of the core, executes its smoke cases and compiles the same files into the app. The proof covers the standalone core's MIR. Floating-point conversion, off-grid calculations, AppKit, native callbacks and ARM64 machine code are outside its scope. The complete GUI still builds with `--unproved`. A [negative test](tests/verification.sh) maps 119 FPS to 1 FPS and checks that the build stops.

<details>
<summary>Existing toolchains and build options</summary>

- Set `OPEN_RATTLE_ROOT` explicitly to use a trusted built checkout. An invalid path stops the build. Setup ignores legacy installations by default.
- To bootstrap with a local compiler you trust, run `root=$(bin/setup --seed /path/to/build/rattle)` and on success `export OPEN_RATTLE_ROOT="$root"`. This skips the AnTT build of stage 1, builds subsequent stages from source and uses a separate cache. See the [build notes](tools/README.md).
- Keep the project and framework folders together. If you move one, use `RATTLEKIT=/path/to/RattleKit ./HelloMac/run`. Choose a new project name starting with a letter and containing only ASCII letters, digits and hyphens. Existing folders are never overwritten.
- Run `bin/test` for the full suite, including a [drawing probe](tests/check.rt) that captures its first frame in `build/probe.png`.

</details>

[![Dragging a cloud window above a garden sends rain through the gap and makes flowers grow](docs/media/borrowed-rain.gif)](https://github.com/KunPang1/RattleKit-demo/blob/main/games/BetweenWindows/README.md)

*Borrowed Rain, a level from [Between Windows](https://github.com/KunPang1/RattleKit-demo/blob/main/games/BetweenWindows/README.md). The game renderer supplies the sample desktop and title bars for this replay. In the game, each scene is a separate Mac window.*

## How the rain crosses windows

1. [Set up the windows](https://github.com/KunPang1/RattleKit-demo/blob/main/games/BetweenWindows/src/main.rt#L441-L465). The game implements [`MultiApp`](src/windows.rt#L77-L102). When a player drags a window, `Change::Frame` gives the game its new bounds.
2. [Compare the frames](https://github.com/KunPang1/RattleKit-demo/blob/main/games/BetweenWindows/src/world.rt#L113-L123). Rain falls when the cloud is above the garden, the centers line up and the gap is small enough.
3. [Draw across the gap](https://github.com/KunPang1/RattleKit-demo/blob/main/games/BetweenWindows/src/art.rt#L660-L705). A transparent [overlay](#multiple-windows) draws the falling drops and lets clicks pass through.

| What to build | Start here |
| --- | --- |
| A first window with a button | [Counter source](examples/hello/src/main.rt) · [Canvas drawing](#canvas) |
| An interactive desktop companion | [Another Me](https://github.com/KunPang1/RattleKit-demo/tree/main/apps/AnotherMe) · [Download ZIP for Apple Silicon](https://github.com/KunPang1/RattleKit-demo/releases/download/anotherme-v1.1.0/AnotherMe-1.1.0-macOS-arm64.zip) · [Windows and gestures](src/windows.rt) |
| A menu bar app for files and screenshots | [Droply](https://github.com/KunPang1/RattleKit-demo/tree/main/apps/Droply) · [Drag and drop](#desktop-panels-and-file-transfer) · [OCR](#on-device-ocr) |
| A puzzle with animated scenes | [OrbitPost](https://github.com/KunPang1/RattleKit-demo/tree/main/games/OrbitPost) · [Mochi Tide](https://github.com/KunPang1/RattleKit-demo/tree/main/games/MochiTide) |
| A sandboxed app bundle | [Signing and packaging](#app-sandbox-and-distribution) |

## Use RattleKit in another project

Place your project next to the RattleKit checkout. Save this as `src/main.rt` in your project.

```rust
#![dialect(Rust)]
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

`bin/build` compiles the app and library using Open Rattle's `arm64-macos` backend. Keep `libRattleKit.dylib` beside command-line executables. It re-exports system frameworks and contains the [ARM64 adapter](native/callbacks.S) for AppKit and Carbon callbacks. The adapter relies on the pinned compiler's function descriptors and register conventions. Run `bin/test` and the Quick Look test below after changing compilers.

`bin/app` and `bin/package` embed and sign the library in `Contents/Frameworks`. `bin/app` accepts an optional final `.icns` argument and signs locally. To include an additional crate that depends only on `core`, use `../RattleKit/bin/build src/main.rt build/Hello math=math/src/lib.rt`.

## App Sandbox and distribution

Save this as `macos.json` next to your project’s 1024×1024 PNG icon. Paths are relative to the configuration file. After compiling, run `../RattleKit/bin/package macos.json local`.

```json
{
  "name": "Hello",
  "bundle_id": "com.example.hello",
  "version": "1.0.0",
  "build": "1",
  "category": "public.app-category.utilities",
  "executable": "build/Hello",
  "icon": "icon.png",
  "files": ["user-selected.read-write"]
}
```

The [packager](bin/package) enables App Sandbox and verifies the signed entitlements. Distribution builds also enable the hardened runtime. Ad hoc local builds lack a Team ID for library validation and leave the hardened runtime off. Request only the file access you need. Each of `user-selected` and `downloads` accepts either `.read-only` or `.read-write`. Use an empty list for container-only apps. Optional fields include `agent` for menu bar apps, `languages` for localizations and `resources` for individual files such as an app-specific privacy manifest.

- `development` signs the app and embedded library with Apple Development, enables the hardened runtime and uses a separate `.development` bundle ID. Open `build/development/Hello Dev.app` and grant permissions to that copy. Keep the same signing identity across builds. Set `RK_DEVELOPMENT_IDENTITY` to the certificate name or SHA-1 if multiple development identities are available. The packager fails if it cannot select a single matching identity. The installer is unsigned.
- `local` appends `.sandbox` to the bundle ID and creates an ad hoc signed app and unsigned test installer. Open `build/local/Hello.app` directly.
- `store` and `testflight` use the configured ID. Set `RK_APP_IDENTITY` and `RK_INSTALLER_IDENTITY` to the full Keychain names of your app and installer distribution identities from the same team. Set `RK_PROFILE` to a matching Mac App Store distribution profile. [TestFlight requires a profile](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles). Store mode can omit it for the unrestricted capabilities offered here.
- Distribution builds fail on missing credentials. Find the results in `build/store` or `build/testflight`. Keep signing material outside the project. Validate with Apple before submission. The tool never uploads.

For automatic signing, use full Xcode with a signed-in developer account and set the `RK_TEAM_ID` environment variable. Both commands allow Xcode to create or update identifiers, certificates and provisioning profiles in the developer portal. The generated export options preserve version and build numbers and export locally.

```sh
../RattleKit/bin/package macos.json archive
xcodebuild -exportArchive -archivePath build/archive/Hello.xcarchive \
  -exportOptionsPlist build/archive/ExportOptions.plist \
  -exportPath build/release -allowProvisioningUpdates
```

Use `desktop::choose_files_at` or drag and drop to obtain user-selected paths for the current session. The framework does not persist access across launches. `sandbox::temporary_folder()` creates a private folder under the app’s temporary directory. Clean it up when finished. Use `desktop::executable_path()` for the current executable, `desktop::resource_text` for bundled UTF-8 text and `desktop::message` for a main-thread alert. The sandbox probe in `bin/test` checks that an unselected external fixture is inaccessible and in-container exports work.

## Windows and events

- Implement `event` and `draw` on [App](src/window.rt). Call `run` once on the main thread. `Window::new` sets the logical size. Set `resizable` to `false` to disable resizing. Resizing preserves the aspect ratio and maps pointer positions back to the logical canvas.
- Coordinates start at the top left and increase downward along the y-axis. `Resize` reports the actual content size in points. `Down`, `Drag`, `Up` and `Move` carry logical coordinates. `Key` reports the macOS hardware key code, Shift state and repeat flag. Space is 49 and Esc is 53.
- `Tick` reports monotonic seconds since launch before each batch of input. The default `frame_rate` of 0 redraws on events. Return 1–240 for animation. Input also requests a redraw. Return `true` from `finished` to quit.
- Use `snapshot(window, &mut app, "example.png")` in place of `run` to save the first frame in a graphical session. Initialize once per process. Exit codes are 0 for success, 2 for invalid dimensions or thread, 3 for view registration failure, 4 for window creation failure and 5 for image write failure.
- `play` plays a named system sound. `load_int` and `save_int` use the app's `NSUserDefaults`. Missing keys return 0. Give each app its own bundle ID.

### Multiple windows

Use [`rattlekit::windows`](src/windows.rt) for multiple independent AppKit canvases. Call `windows::run("Example", &mut app)` once on the main thread. The [working example](tests/windows.rt) moves and resizes a window, shows a transparent overlay, then minimizes, restores and closes a window.

```rust
use rattlekit::{pt, rect, windows::{Desktop, Spec}};

// In MultiApp::setup, return a Vec<Spec>. The vector index is the window ID.
let mut tank = Spec::new("Water", rect(400.0, 210.0, 320.0, 220.0));
tank.min.w = 170.0;
let trail = Spec::overlay(rect(0.0, 0.0, 64.0, 64.0));

// In event or tick, map a point in window 0 to window 1.
let screen = desktop.to_screen(0, pt(45.0, 80.0));
let local = desktop.from_screen(1, screen);
```

- Implement `MultiApp::setup`, `event`, `tick` and `draw`. Each visible window gets its own canvas. The clock uses elapsed seconds. `frame_rate` defaults to 30 and is clamped to 1–120. Check `active()` to throttle background animation.
- `Change::Input` carries mouse or key events. `Change::Frame` reports initial content bounds and subsequent geometry changes. `Change::Minimized(bool)` reports completed transitions. `Change::Closed` retires the ID. The loop exits when all regular windows close or `finished()` returns true.
- `frame`, `place` and `visible_area` use points from the primary screen's top left, with positive Y downward. Content frames exclude title bars. Coordinates may be negative. Use `limits` to update size constraints, `set_title`, `show`, `focus`, `minimize` and `close` to manage windows.
- `Spec::overlay` creates a hidden, transparent canvas that floats above windows, passes clicks through and hides on deactivation. Call `show(id, true)` to reveal it. All operations target the app's own windows and need no screen capture or Accessibility permission.

### Window geometry and collisions

These two windows share an edge at screen x = 0. A point on that edge belongs to the window on the right. The two frames have no area in common.

```rust
use rattlekit::{pt, rect};

let a = rect(-320.0, 40.0, 320.0, 200.0);
let b = rect(0.0, 40.0, 100.0, 100.0);
let p = pt(8.5, 10.0);
assert!(a.fits_window());
assert!(!a.intersects(b));
assert!(!a.contains(b.origin));
assert_eq!(a.from_screen(a.to_screen(p)), p);
```

| [API](src/geometry.rt) | [Properties proved for the integer core](verified/src/geometry.rt) |
| --- | --- |
| `Rect::fits_window`, `Desktop::place` | Per axis, the absolute origin is below 10 million points and length is 1–16384 points inclusive. For ordered limits, clamping preserves in-range sizes and selects the nearest limit otherwise. |
| `Rect::center`, `contains` | The doubled center preserves half ticks. Hits include the left and top edges and exclude the right and bottom edges. |
| `Rect::intersects` | Both axes must overlap by a positive length. Swapping the frames preserves the answer. Empty rectangles and edge or corner contact never count. |
| `Rect::to_screen`, `from_screen` | The corresponding `Desktop` methods share these translations. Adding and subtracting the origin on each axis restores the input in either order. |

**Verification result** · `bin/verify` passed with Open Rattle `87e28cb24`. The geometry module has 12 total functions and 20 postconditions. The [geometry checks](tests/geometry.sh) also confirmed that the prover rejects five deliberate changes to size validation, hit edges, overlap, translation and clamping.

The proof covers inputs exactly representable in signed 32-bit ticks of 1/64 point. Arithmetic widens to 64 bits. The [adapter](src/geometry.rt) keeps off-grid values in floating point without snapping them to the grid. [Regression tests](tests/geometry.rt) and [window tests](tests/windows.rt) exercise the adapter and AppKit outside the proof.

### Desktop companions and local state

[Activity](src/activity.rt) exposes independent, on-demand samples. Calling the clock never queries the foreground app or idle timer.

```rust
use rattlekit::{activity, sandbox};

let now = activity::now();
let local = activity::local_time(now.unix);
if let Some(dir) = sandbox::application_support("MyApp") {
    let path = format!("{}/last-open", dir);
    let saved = sandbox::write_atomic(&path, now.unix.to_string().as_bytes());
}
```

- Use `LocalTime.unix` for elapsed seconds. `day`, `hour` and `minute` are local calendar values. `activity::idle_seconds()` reports elapsed time since input. `activity::frontmost_bundle()` returns an optional bundle identifier. Neither function registers listeners or stores history. Ask before sampling app activity and keep only the data your app actually needs.
- For a menu bar app without a visible main window, return `Some("pawprint.fill")` from `MultiApp::status_symbol`, implement `status_menu` and handle its IDs in `menu_action`. Include a Quit command that makes `finished()` true. Set `"agent": true` in the package configuration. The status menu also opens on a canvas right-click.
- Use `desktop.hide_on_close(id, true)` for an optional inspector. The red close button and `request_close` hide it, `focus` reopens it and `close` still retires the window. Use `all_spaces(id, true)` to carry a nonactivating overlay across Spaces. See the [resident example and lifecycle test](tests/resident.rt).
- `desktop.pointer()` and `desktop.front_window()` return global top-left desktop points and optional bounds of a normal window of the front external app. The latter is best effort, excludes this process, and exposes no title or pixels. Poll sparingly.
- Use `desktop.opacity(id, alpha)` (0 to 1) and `desktop.pass_through(id, enabled)` (overlays only) independently of window level. Override `MultiApp::gesture` for `windows::Gesture::Click(point, count)` just before the regular mouse down, `Scroll(point, dx, dy)` or `Magnify(point, fraction)`. Locations are view-local and count follows system double-click settings.
- `activity::playing_any(&["com.apple.Music", "com.spotify.client"])` checks for an active Core Audio output stream from any listed bundle, including background apps. It returns `None` if process enumeration fails. A silent stream can still count. No audio or track metadata is read.
- For a persistent click-through scene behind a pet, create another overlay, call `desktop.backdrop(id, true)`, optionally `desktop.all_spaces(id, true)`, then `desktop.show(id, true)`. It stays above normal windows and below interactive overlays. Passing `false` restores the default overlay mode.
- Start with `windows::Spec::overlay`. Call `desktop.interactive_overlay(id, true)` before `show` to let the transparent canvas receive clicks and stay visible when another app has focus. Pass `false` to restore click-through behavior. `desktop.visible_area_at(point)` finds the usable display rectangle at a global point.
- Call `desktop.accept_files(id, true)` to enable Finder drops. Implement `MultiApp::file_hover` and `MultiApp::files` to receive hover state and owned paths per window. In a sandbox use `user-selected.read-only` for import. Copy what you need during access.
- `files::thumbnail_png(input, output, max_pixels)` writes an orientation-corrected first frame to a new path. The longest edge is capped at 1–4096 pixels as requested. `sandbox::write_atomic` replaces a file in an existing writable directory.

See the [window test](tests/windows.rt) and [clock and file examples](tests/activity.rt).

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

- `files::import_sheet(source, new_png, width, height, allow_still)` accepts PNG or WebP, a directory containing `spritesheet.webp` or `spritesheet.png`, or a ZIP containing one such sheet. It reads up to 32 MiB without extracting archive paths. Returns `Some(true)` for the requested dimensions, `Some(false)` for an allowed standalone still (scaled to at most 512 px), and `None` on failure.
- `Canvas::sprite(area, path, columns, rows, column, row)` draws a bottom-aligned frame from a regular grid. Index from zero at the top left. The cache uses immutable paths, so give each new sheet a new path.

## Desktop panels and file transfer

The [shelf example](examples/shelf/src/main.rt) accepts Finder file URLs and lets you drag them back out. Build it with `bin/build examples/shelf/src/main.rt build/shelf` and run `build/shelf`. The [desktop module](src/desktop.rt) wraps AppKit and Carbon. Keep UI calls on the main thread. Choose either `run` or `run_panel` once per process.

| API | Use |
| --- | --- |
| `desktop::Panel::new("tray.fill")`, `run_panel(window, options, &mut app)` | One floating, translucent accessory window across Spaces with a status item. Set `handle` to a draggable logical rectangle, `edge_width` to a right-edge reveal threshold in points and `hot_key` to a virtual key code for Control–Option plus that key. |
| `Panel.glass = true` | Use regular [NSGlassEffectView](https://developer.apple.com/documentation/appkit/nsglasseffectview) on macOS 26+, with an NSVisualEffectView fallback. Keep the canvas background transparent. |
| `App::appearance()`, `Canvas.dark` | Return `desktop::Appearance::{System, Light, Dark}`. Read the resolved appearance when drawing. System is the default. |
| `App::status_menu()`, `App::menu_action(id)` | Return a vector of `desktop::MenuItem` actions, checked choices, separators or submenus. The panel sends selected IDs to the application loop. An empty menu preserves the one-click toggle. |
| `desktop::popup_status_menu(at)`, `desktop::toggle_panel()` | Open the same menu at a logical canvas point or toggle visibility. |
| `App::edge_enabled()`, `desktop::prompt_with_buttons` | Temporarily disable edge reveal without removing its threshold, or supply localized confirmation and cancellation labels. |
| `desktop::show_panel()`, `desktop::hide_panel()` | Change panel visibility on the next event loop pass. Handle `Input::ShortcutUnavailable` if another app owns the shortcut. |
| `App::accepts_files`, `App::desktop` | Return true to receive `Input::Files(Vec<String>)` and `Input::Hover`. Panel command keys use `Input::Command`. Scroll events carry vertical deltas. |
| `Canvas::drag_files(area, paths)` | Register copy-only file URLs for a logical hit area each frame. Handle `Input::DragEnded` for the result. The source must exist. |
| [`quicklook::show(&paths, index)`, `toggle`, `close`](src/quicklook.rt) | Call on the main thread with a visible window, absolute paths and a zero-based index. Show or toggle returns false for unavailable input. Bind Space (49) without key repeat as in the [shelf example](examples/shelf/src/main.rt). |
| `quicklook::is_visible()`, `quicklook::current_index()`, `App::preview_changed(index)` | Query the native panel or follow its selection. Space and Esc dismiss it. Arrows navigate a multi-file preview. Close it before replacing the underlying list. |
| `App::double_click(point)` | Optional callback following the second mouse-up. |
| `Canvas::file_thumbnail(area, path)` | Fit an orientation-corrected ImageIO thumbnail into a rectangle. The in-memory cache uses the path, modification time, size and resolution. Unsupported files and decode failures use Finder icons. |
| `Canvas::file_icon`, `Canvas::symbol` | Draw Finder icons and system symbols in a rectangle. |
| `desktop::paste()`, `desktop::copy_files(paths)` | Read file URLs, PNG data or text on demand, or copy file URLs. `with_clipboard(true, callback)` gives tests a private board. |
| `desktop::choose_files_at(prompt, folders_only, multiple, directory)` | Pass `Some(absolute_directory)` to choose the initial folder or `None` to use the system default. |
| `desktop::choose_files(prompt, folders_only, multiple)`, `prompt`, `reveal`, `downloads` | Show a native file picker, ask for text, reveal a file in Finder or resolve Downloads. |
| `files::export(paths, directory, &job)` | Run on a worker for large inputs. [Export](src/files.rt) supports ZIP archives, numbered copies and JPEG/PNG conversion. Returns a new output path or a message. Use absolute paths. |

The [desktop tests](tests/desktop.rt) exercise a private pasteboard, collision handling, conversion, ZIP validation and failure cases. Exports use Foundation, ImageIO and the macOS SDK’s libarchive in a private staging directory. ZIP rejects nested links and special files. They reject top-level symbolic links, destinations inside an input and invalid prefixes. The final rename refuses to replace existing output.

To exercise [Quick Look](tests/quicklook.rt) in a graphical session, run these commands after `bin/test`. The test briefly opens the native preview panel, switches files and checks that it can reopen after dismissal.

```sh
bin/build tests/quicklook.rt build/quicklook
build/quicklook "$PWD/README.md" "$PWD/build/probe.png"
```

## Capture, pins and local history

The [Rattle API](src/tools.rt) wraps [Objective-C framework calls and native views](native). The build includes these in the signed adapter library. Call UI services on the main thread.

| API | Usage |
| --- | --- |
| `tools::toast(message)` | Briefly show a click-through message on the pointer’s screen without taking focus. An empty message dismisses it. |
| `tools::capture(kind, output, chinese)` | Start from a user action. Choose `Capture::Area`, `Window` or `Display`. Pass a fresh absolute PNG path. Only starting capture requests screen access. |
| `tools::annotate(input, output, chinese)` | Open the native markup window with arrow, rectangle, pen, text, mosaic, crop and undo/redo. Writes a separate PNG. |
| `tools::pin_image`, `pin_text` | Return a window ID or zero on failure. Control pins with `opacity`, `click_through`, `restore_pins` and `close_pins`. For management calls, ID zero targets all pins. |
| `tools::recognize(path)`, `sample_color()` | Run English and Simplified Chinese OCR with Vision or get HEX and RGB values from the system sampler. |
| `tools::search`, `confirm`, `save_copy` | Present a search field, confirmation dialog or save panel. |
| `App::shortcuts()` | For a panel with a `hot_key`, return extra Control–Option virtual key codes paired with menu command IDs. |
| `Clipboard::revision()`, `changed(&mut revision, excluded)` | After opt-in, take a baseline before polling. Private markers and comma-separated source exclusions are best effort. |
| [`history::Store`](src/history.rt) | SQLite streams with entry and byte budgets, favorites, expiration and deletion. Use `sandbox::application_support` for local storage. |

Capture overlays accept selection and Escape without activating the host app. Check `desktop::is_active()` on the main thread before calling `desktop::show_panel()` if a global shortcut should leave focus in the user's app.

While waiting for work, return a positive `frame_rate()` and drain `tools::poll()` on `Event::Tick`. Match `Completion` for results, cancellation and errors. See the [example](tests/tools.rt). `bin/test` uses synthetic images and private pasteboards. Set `RK_CAPTURE_TEST=1` to include a ScreenCaptureKit round trip targeting only the test process’s pin window. Test desktop authorization, monitor selection and color picking separately.

### On-device OCR

Call `tools::prewarm_ocr()` at startup and `tools::recognize_with` when the user picks an image. Both return without waiting for Vision.

```rust
use rattlekit::tools;
tools::prewarm_ocr();
tools::recognize_with(path, tools::OcrOptions {
    trim_margins: true,
    cache: true,
});
```

- Warm-up runs once with synthetic English and Chinese text. It produces no completion. A request made during preparation waits on the same serial worker. Read `tools::ocr_stage()` for the active phase (`Idle`, `Warming`, `Reading`, `Trimming`, `Recognizing` or `Retrying`). Use `tools::poll()` for `Completion::Recognized(text)` or `RecognitionFailed`, including cache hits.
- Trimming checks single upright images from 1 to 12 megapixels for uniform outer margins. It keeps padding and requires at least 35% area savings. Empty or failed cropped recognition retries the full image. For layout-sensitive text, `tools::recognize(path)` always uses the full image without caching.
- The optional memory cache stores recognized text by file content and trimming mode. Its eviction targets are 24 entries and 1 MiB. Call `tools::clear_ocr_cache()` when discarding sensitive history. This also isolates writes from outstanding requests, which still deliver their results.

Run `tests/ocr.sh` to test the worker and measure warm-up, full-frame, cropped and cached recognition. Additional image paths are optional. The test compares the returned text with full-frame recognition.

## Scope and credits

Use `run` for one canvas or `windows::run` for a set of independent windows. Native helper windows support multiple pins, selection overlays and one markup editor. Drawn buttons lack individual accessibility nodes. General multi-document windows and Metal rendering are outside the current scope.

Rattle compiles the app and library from `.rt` files written in its Rust dialect. The system interface uses the Objective-C runtime, the C ABI and platform support from the toolchain. See [proof coverage](#build-from-source-and-verify) for the verified core and its boundaries.

The [Objective-C bindings](src/objc.rt) and parts of the [window registration and event loop](src/window.rt) adapt code from [battle](https://github.com/midagedev/battle/tree/ea0f5a881ec3bcb64884e8881541bd3e983d556e). The packager includes the [original MIT notice](NOTICE-battle.txt) in the app resources alongside the [RattleKit MIT license](LICENSE).
