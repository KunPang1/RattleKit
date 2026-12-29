# RattleKit

[English](README.md) · **简体中文**

**用 [Open Rattle](https://github.com/openrattleorg/rattle) 编写原生 macOS 应用和游戏。** 用 Core Graphics 绘图，用 AppKit 处理输入，还能为每个窗口分配独立画布。适用于搭载 Apple 芯片、运行 macOS 15 或更高版本的 Mac。

[跑通第一个窗口](#跑通第一个窗口) · [查看接口](#窗口和事件) · [下载示例](https://github.com/KunPang1/RattleKit-demo/blob/main/README.zh-CN.md#下载) · [MIT 许可](LICENSE)

## 跑通第一个窗口

在 Mac 的终端里进入想存放 **HelloMac** 的目录，执行下面两行命令。需要 Apple 芯片、macOS 15 或更高版本、Apple 命令行工具和 Python 3.9 或更高版本。默认从源码构建还需要 [rustup](https://rustup.rs/)。若没有 Git，先运行 `xcode-select --install`。

```sh
git clone --depth 1 https://github.com/KunPang1/RattleKit.git
RattleKit/bin/new HelloMac
```

点击 **Click me +1** 或按空格让计数器加一，按 Esc 退出。试着修改 `HelloMac/src/main.rt` 里的问候语，再执行 `./HelloMac/run` 看效果。签名后的应用在 `HelloMac/build/HelloMac.app`。

已有可信的本地安装时，可将第二条命令换成 `RattleKit/bin/new --quick HelloMac`。启动脚本会记住这个选择。快速模式会核对编译器的 SHA-256，无需联网或安装 Rust。本地脚本、库和证明缓存仍需自行信任。执行 `bin/new --quick HelloMac` 会创建可编辑项目，之后用 `./HelloMac/run` 继续复用本地工具链。

已经克隆了框架？在 RattleKit 目录运行 `bin/run` 就能直接体验[计数器](examples/hello/src/main.rt)，无需新建项目。

## 从源码构建和验证

默认情况下，[bin/setup](bin/setup) 从 GitHub 获取固定的 [Open Rattle 源码](https://github.com/openrattleorg/rattle/tree/87e28cb248b464167978c136681bb7fb07b39389/rattle/bootstrap/macos)，用 Cargo 构建 AnTT，再用 AnTT 生成第一阶段的编译器。第零阶段使用一份[引导脚本补丁](tools/README.md#stage-0-compatibility)，按上游参考实现补齐导入步骤。随后编译器会编译自身，第三、四阶段的二进制必须逐字节一致。首次构建可能需要数小时。后续构建复用 `~/.local/share/rattlekit` 下的本地结果。

```sh
cd RattleKit
unset OPEN_RATTLE_ROOT
bin/setup --from-source
bin/verify
bin/test
```

[完整构建与验证日志](docs/verification/2026-12-29-arm64-macos.txt) · 2026 年 12 月 29 日（UTC），在运行 macOS 27.4 的 Apple 芯片 Mac 上，从空的默认安装目录构建了[该版本](https://github.com/KunPang1/RattleKit/tree/72d61b49f718ac4bb8fce5550388afbf2b145b54)固定的工具链，全程未使用现成的 Rattle 编译器。构建耗时 2 小时 52 分钟，第三、四阶段的编译器逐字节一致。随后 `bin/verify` 用时 14.6 秒，检查了全部 42 个逻辑库，`theorem` 和 `verdict` 均通过。日志中的本机路径已匿名化。

[几何核心](verified/src/geometry.rt)证明 1/64 点整数网格上的边界检查、尺寸限制、点命中、矩形相交和坐标往返。[事件核心](verified/src/main.rt)包含四个函数、18 条后置条件。两个事件循环各自调用其中一部分。

| 事件循环 | 调用的已证明规则 | 点击和重绘行为 |
| --- | --- | --- |
| [单窗口和面板](src/window.rt) | `double_click`、`should_draw`、`frame_rate` | 松开鼠标时，若保留了对应的按下记录且点击次数为 2，则判为双击。暂停动画时输入仍可触发重绘。定时重绘上限为 240 FPS。 |
| [多窗口](src/windows.rt) | `keeps_alive`、`frame_rate` | 按下鼠标时通过 `Gesture::Click` 转发系统点击次数。有待处理事件或定时到期时刷新，上限为 120 FPS。点击转发和这个循环的重绘条件未纳入证明。 |

每次应用构建都先用 AnTT 对同一份核心源码执行 `theorem` 和 `verdict`，运行验证产物，通过后才继续编译 GUI。证明覆盖独立核心的 MIR。浮点数转换、网格外的计算、AppKit、原生回调以及 ARM64 机器码都在证明范围之外。完整应用仍用 `--unproved` 编译。[反例测试](tests/verification.sh)会故意把 119 FPS 映射成 1 FPS，确认构建失败。

<details>
<summary>已有工具链和构建选项</summary>

- 通过 `OPEN_RATTLE_ROOT` 显式指定你信任的已构建源码目录。设置无效时会报错。默认不会自动选取旧工具链。
- 若信任本地编译器，可先执行 `root=$(bin/setup --seed /path/to/build/rattle)`，成功后再执行 `export OPEN_RATTLE_ROOT="$root"`。这会跳过 AnTT 生成第一阶段编译器的步骤，后续阶段仍从源码构建，缓存单独存放。详见[构建说明](tools/README.md)。
- 项目和框架可以一起移动。若单独移动了其中一个，运行 `RATTLEKIT=/path/to/RattleKit ./HelloMac/run`。项目名以英文字母开头，可包含英文字母、数字和连字符。新建项目不会覆盖已有目录。
- 运行 `bin/test` 执行完整测试，其中的[图形探针](tests/check.rt)会把第一帧保存到 `build/probe.png`。

</details>

[![把雨窗拖到旱园上方，雨滴穿过窗口之间的空隙，花朵逐渐绽放](docs/media/borrowed-rain.gif)](https://github.com/KunPang1/RattleKit-demo/blob/main/games/BetweenWindows/README.zh-CN.md)

*《窗口之间》第三关「借一场雨」。演示中的桌面和标题栏由游戏渲染器绘制，实际游玩时，每片风景都是独立的 Mac 窗口。*

## 雨怎么从一扇窗落到另一扇窗

1. [创建窗口](https://github.com/KunPang1/RattleKit-demo/blob/main/games/BetweenWindows/src/main.rt#L441-L465)。游戏实现 [`MultiApp`](src/windows.rt#L77-L102)，玩家拖动窗口时，`Change::Frame` 会传来新的位置和尺寸。
2. [判断能否下雨](https://github.com/KunPang1/RattleKit-demo/blob/main/games/BetweenWindows/src/world.rt#L113-L123)。当雨窗位于旱园上方，两窗中心对齐、间距合适时，花园就能接到雨水。
3. [画出跨窗雨滴](https://github.com/KunPang1/RattleKit-demo/blob/main/games/BetweenWindows/src/art.rt#L660-L705)。一层[透明画布](#多窗口)在两窗之间绘制雨滴，鼠标点击仍能穿透。

| 想做什么 | 从这里开始 |
| --- | --- |
| 第一个带按钮的窗口 | [计数器源码](examples/hello/src/main.rt) · [画布绘制](#画布) |
| 可交互的桌面伙伴 | [另一个我](https://github.com/KunPang1/RattleKit-demo/blob/main/apps/AnotherMe/README.zh-CN.md) · [下载 Apple 芯片版 ZIP](https://github.com/KunPang1/RattleKit-demo/releases/download/anotherme-v1.1.0/AnotherMe-1.1.0-macOS-arm64.zip) · [窗口与手势](src/windows.rt) |
| 处理文件和截图的菜单栏工具 | [Droply](https://github.com/KunPang1/RattleKit-demo/blob/main/apps/Droply/README.zh-CN.md) · [文件拖放](#桌面面板和文件传递) · [文字识别](#本机文字识别) |
| 带动画的益智游戏 | [星际邮差](https://github.com/KunPang1/RattleKit-demo/blob/main/games/OrbitPost/README.zh-CN.md) · [麻薯潮汐](https://github.com/KunPang1/RattleKit-demo/blob/main/games/MochiTide/README.zh-CN.md) |
| 带沙盒的应用包 | [签名与打包](#沙盒与商店打包) |

## 在另一个工程中使用

假设两个项目并排放置。在你自己的工程中保存以下 src/main.rt 文件。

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

在该工程根目录执行

```sh
../RattleKit/bin/build src/main.rt build/Hello
../RattleKit/bin/app build/Hello build/Hello.app local.example.hello
open build/Hello.app
```

`bin/build` 用 Open Rattle 的 `arm64-macos` 后端编译应用与库。在命令行运行时，请把 `libRattleKit.dylib` 留在可执行文件旁。它导出系统框架接口，包含用于 AppKit 和 Carbon 回调的 [ARM64 适配代码](native/callbacks.S)。该代码依赖上述版本的函数描述符和寄存器约定，升级编译器后请运行 `bin/test` 和下方的快速查看测试。

`bin/app` 与 `bin/package` 会将动态库嵌入 `Contents/Frameworks` 并签名。`bin/app` 最后可加 `.icns` 图标路径，使用本机临时签名。要直接引用只依赖 `core` 的额外 crate，可执行 `../RattleKit/bin/build src/main.rt build/Hello math=math/src/lib.rt`。

## 沙盒与商店打包

将以下内容保存为项目里的 `macos.json`，准备一张 1024×1024 PNG 图标。路径相对于配置文件。构建好可执行文件后运行 `../RattleKit/bin/package macos.json local`。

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

[打包工具](bin/package)开启 App Sandbox 并检查签名和实际权限。发行构建同时开启强化运行时。本地临时签名缺少用于动态库验证的团队标识，因此本地测试包不开启强化运行时。按需声明 `user-selected` 或 `downloads` 的 `.read-only` 或 `.read-write` 权限。无需外部文件时用空数组。可选的 `agent` 控制菜单栏应用模式，`languages` 设置本地化，`resources` 将文件平铺到应用资源目录，可包含应用自己的隐私清单。

- `development` 使用 Apple 开发证书签名应用和内嵌库，启用强化运行时，标识追加 `.development`。打开 `build/development/Hello Dev.app`，单独为该版本授权。后续构建应保持签名身份一致。有多张开发证书时，设置 `RK_DEVELOPMENT_IDENTITY` 指定证书名称或 SHA-1。无法唯一确定证书时会停止打包。测试安装包不签名。
- `local` 在标识后追加 `.sandbox`，生成本机临时签名的应用和未签名的测试安装包。直接打开 `build/local/Hello.app` 即可测试。
- `store` 和 `testflight` 使用正式标识。设置 `RK_APP_IDENTITY` 和 `RK_INSTALLER_IDENTITY` 为钥匙串中同一团队的发行证书全名。将 `RK_PROFILE` 指向匹配的 Mac App Store 描述文件。[TestFlight 需要描述文件](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles)。仅使用此工具提供的非受限权限时，商店模式可以省略描述文件。
- 发行模式缺少凭据会报错。产物位于 `build/store` 或 `build/testflight`，没有自动上传步骤。请在项目之外保管签名资料，上传前在 Apple 工具中验证安装包。

也可用完整 Xcode 做自动签名。在 Xcode 登录开发者账号，设置环境变量 `RK_TEAM_ID`，按下面的示例归档并导出。两个命令都允许 Xcode 在开发者后台创建或更新标识、证书和描述文件。导出选项保留原版本与构建号，且仅导出到本地。

```sh
../RattleKit/bin/package macos.json archive
xcodebuild -exportArchive -archivePath build/archive/Hello.xcarchive \
  -exportOptionsPlist build/archive/ExportOptions.plist \
  -exportPath build/release -allowProvisioningUpdates
```

用 `desktop::choose_files_at` 或拖放取得用户授权的路径。本例只在当前会话使用，不保存跨启动授权。`sandbox::temporary_folder()` 在容器临时目录创建独立目录，调用方负责清理。`desktop::executable_path()` 返回当前可执行文件的路径。`desktop::resource_text` 读取 UTF-8 资源，`desktop::message` 在主线程显示原生提示框。`bin/test` 还会验证沙盒拒绝读取未经授权的外部样本、允许容器内导出。

## 窗口和事件

- 实现 [App](src/window.rt) 的 event 与 draw，在主线程调用一次 run。Window::new 指定逻辑尺寸。默认允许缩放，设 resizable 为 false 可以关闭。缩放保留宽高比，指针坐标自动换算到逻辑画布。
- 原点在左上角，正 y 朝下。Resize 携带真实内容区的点尺寸。Down、Drag、Up、Move 携带逻辑坐标。Key 提供 macOS 硬件键码、Shift 和重复标记。键码 49 是空格，53 是 Esc。
- Tick 是从启动以来的单调秒数，在一批输入前更新。frame_rate 默认返回 0，仅随事件刷新。动画可返回 1 至 240，输入也会请求重绘。finished 返回 true 退出。
- snapshot(window, &mut app, "example.png") 替代 run，保存初始帧后返回。需图形登录会话。每个进程只初始化一次。返回值 0 表示成功，2 表示尺寸或线程非法，3 表示视图类注册失败，4 表示窗口创建失败，5 表示截图写入失败。
- play 播放系统命名音效。load_int 和 save_int 使用当前应用的 NSUserDefaults，缺失值为 0。请给每个应用使用独立的 bundle ID。

### 多窗口

使用 [`rattlekit::windows`](src/windows.rt) 创建多块独立的 AppKit 画布。在主线程调用一次 `windows::run("Example", &mut app)`。[可运行示例](tests/windows.rt) 演示了移动窗口、调整宽度、显示透明浮层、最小化、还原和关闭。

```rust
use rattlekit::{pt, rect, windows::{Desktop, Spec}};

// 在 MultiApp::setup 中返回 Vec<Spec>，下标就是固定的窗口 ID。
let mut tank = Spec::new("Water", rect(400.0, 210.0, 320.0, 220.0));
tank.min.w = 170.0;
let trail = Spec::overlay(rect(0.0, 0.0, 64.0, 64.0));

// 在 event 或 tick 中，把窗口 0 内的点转换到窗口 1。
let screen = desktop.to_screen(0, pt(45.0, 80.0));
let local = desktop.from_screen(1, screen);
```

- 实现 `MultiApp` 的 `setup`、`event`、`tick` 和 `draw`。每个可见窗口独立绘制。时钟从启动开始按秒计，`frame_rate` 默认 30，范围为 1–120。可用 `active()` 判断是否需要降低后台帧率。
- `Change::Input` 分发鼠标和键盘事件，`Change::Frame` 报告初始位置和后续变化，`Change::Minimized(bool)` 通知最小化和还原结果，`Change::Closed` 表示该 ID 已关闭。所有普通窗口关闭或 `finished()` 返回真时退出。
- `frame`、`place` 和 `visible_area` 使用桌面点坐标。主屏幕左上角为原点，Y 轴向下，可出现负坐标。窗口矩形不含标题栏。用 `limits` 修改尺寸约束，用 `set_title`、`show`、`focus`、`minimize` 和 `close` 管理窗口。
- `Spec::overlay` 创建默认隐藏的透明浮层，鼠标点击会穿透，应用失去焦点时自动隐藏。调用 `show(id, true)` 显示。接口只管理应用自己的窗口，无需录屏和辅助功能权限。

### 窗口几何与碰撞

相邻窗口可以共用一条边。下例中，屏幕横坐标 0 落在右侧窗口的左边界，两个窗口没有重叠。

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

| [接口](src/geometry.rt) | [整数核心证明的性质](verified/src/geometry.rt) |
| --- | --- |
| `Rect::fits_window`、`Desktop::place` | 每个轴的原点绝对值小于 1000 万点，边长在 1 至 16384 点内。给定有序上下限，普通窗口的尺寸限制会保留范围内的值，把越界值调整到对应边界。 |
| `Rect::center`、`contains` | 先计算中心坐标的两倍，保留半格精度。命中范围包含左边和上边，排除右边和下边。 |
| `Rect::intersects` | 两个轴都要有正长度的重叠。交换矩形不改变结果。空矩形、仅接触边或角均不碰撞。 |
| `Rect::to_screen`、`from_screen` | 与 `Desktop` 的同名方法共用逻辑。逐轴加减窗口原点，两个方向的往返转换均恢复原坐标。 |

**验证结果**　Open Rattle `87e28cb24` 的 `bin/verify` 运行通过，几何部分包含 12 个全函数和 20 条后置条件。[几何测试](tests/geometry.sh)还会分别改错尺寸边界、命中边界、相交条件、坐标符号和尺寸限制，验证证明器拒绝这五个反例。

证明覆盖以 1/64 点为单位、可由有符号 32 位整数精确表示的输入。中间计算使用 64 位整数。[浮点适配层](src/geometry.rt)对网格外的值直接使用浮点计算，避免强制取整。适配层和 AppKit 行为由[回归测试](tests/geometry.rt)和[窗口测试](tests/windows.rt)检查，不在证明范围内。

### 桌面伙伴与本地状态

[活动接口](src/activity.rt) 只在调用时取样。读时钟不会查询前台应用或空闲时长。

```rust
use rattlekit::{activity, sandbox};

let now = activity::now();
let local = activity::local_time(now.unix);
if let Some(dir) = sandbox::application_support("MyApp") {
    let path = format!("{}/last-open", dir);
    let saved = sandbox::write_atomic(&path, now.unix.to_string().as_bytes());
}
```

- 用 `LocalTime.unix` 计算经过的秒数，`day`、`hour` 和 `minute` 表示本地日历时间。`activity::idle_seconds()` 返回距上次输入的秒数，`activity::frontmost_bundle()` 返回可选的前台应用标识。两个函数都不会注册监听或记录历史。建议先征得用户同意再采样，并只保留实际需要的数据。
- 菜单栏常驻应用可以在没有可见主窗口时启动。让 `MultiApp::status_symbol` 返回 `Some("pawprint.fill")`，实现 `status_menu` 和 `menu_action`，提供让 `finished()` 返回真的退出操作。打包配置中加上 `"agent": true`。右键点击画布也能使用同一份菜单。
- 对可选的设置窗调用 `desktop.hide_on_close(id, true)`，点击红色关闭按钮或调用 `request_close` 都会隐藏窗口。`focus` 可重新打开，`close` 仍会彻底关闭窗口。用 `all_spaces(id, true)` 让不抢焦点的透明浮窗跟随桌面空间。参阅[常驻模式示例与生命周期测试](tests/resident.rt)。
- `desktop.pointer()` 返回鼠标的全局坐标。`desktop.front_window()` 尝试获取前台其他应用普通窗口的边界，可能返回空。两个接口以主屏左上角为原点，不返回标题或像素，建议低频查询。
- 用 `desktop.opacity(id, alpha)` 调节透明度（0 到 1），`desktop.pass_through(id, enabled)` 独立切换浮层的点击穿透。实现 `MultiApp::gesture` 可接收常规按下事件前的 `windows::Gesture::Click(point, count)`、滚动 `Scroll(point, dx, dy)`、捏合 `Magnify(point, fraction)`。位置为视图内坐标，连击次数遵循系统设置。
- `activity::playing_any(&["com.apple.Music", "com.spotify.client"])` 检查指定应用是否有活跃的 Core Audio 输出流，支持后台应用。进程枚举失败时返回 `None`。静音流也可能计入，不读取音频或曲目信息。
- 在桌宠背后放置可点击穿透的常驻场景时，另建一个浮层，调用 `desktop.backdrop(id, true)`，按需调用 `desktop.all_spaces(id, true)`，再调用 `desktop.show(id, true)`。场景位于普通窗口之上、交互浮层之下。传入 `false` 恢复默认浮层模式。
- 创建 `windows::Spec::overlay`，显示前调用 `desktop.interactive_overlay(id, true)`，透明画布就能接收鼠标事件，应用失焦时仍然可见。传入 `false` 恢复点击穿透。用 `desktop.visible_area_at(point)` 查询桌面坐标对应的屏幕可用范围。
- 调用 `desktop.accept_files(id, true)` 接受 Finder 的文件拖入，实现 `MultiApp::file_hover` 和 `MultiApp::files`，按窗口接收悬停状态与路径。沙盒内可使用 `user-selected.read-only` 导入，在获得访问权期间复制所需内容。
- `files::thumbnail_png(input, output, max_pixels)` 按图片朝向生成首帧 PNG，输出路径必须是新文件，最长边限制可指定为 1–4096 像素。`sandbox::write_atomic` 在已有可写目录内原子替换文件。

参阅[多窗口测试](tests/windows.rt)和[时间与文件示例](tests/activity.rt)。

## 画布

[Canvas](src/canvas.rt) 保存绘图命令。AppKit 重绘期间不持有对应用状态的借用。每次 draw 生成完整画面。

| 接口 | 用法 |
| --- | --- |
| pt、rect、Rect::contains、Rect::center | 坐标、命中检测。矩形右边与下边不包含在内 |
| fill、border、button | 圆角矩形、描边和按钮外观。点击由应用用相同矩形判定 |
| ellipse、disk、ring、line、polygon | 椭圆、圆、圆环、折线和多边形。ellipse 线宽 0 表示填充 |
| gradient、glow、fade | 竖向渐变、径向光晕和透明度。实色用 sRGB 0xRRGGBB |
| linear_gradient(from, to, colors) | 沿两点方向在当前裁剪区绘制等间隔多色渐变，两端延伸首尾色。颜色少于两个或两点重合时跳过 |
| text、label | 单行系统字体，支持中文。label 最后一个参数 0、0.5、1 分别表示左、中、右锚点 |
| push、clip、pop | 平移、顺时针弧度旋转、缩放、矩形或椭圆裁剪。每次 push 或裁剪对应一次 pop |
| clip_round(area, radius)、clip_polygon(points) | 圆角矩形和闭合多边形裁剪。多边形至少传入三个顶点 |

- `files::import_sheet(source, new_png, width, height, allow_still)` 接受 PNG、WebP、包含 `spritesheet.webp` 或 `spritesheet.png` 的文件夹，或包含一张这类动作图的 ZIP。读取上限为 32 MiB，不按压缩包内的路径解压文件。尺寸匹配时返回 `Some(true)`，允许单图且导入为静态图时返回 `Some(false)`（最长边 512 像素），失败时返回 `None`。
- `Canvas::sprite(area, path, columns, rows, column, row)` 从均匀网格中取出一帧，等比缩放并底部对齐。行列索引从左上角的 0 开始。缓存以路径为键，每张新图需使用新路径。

## 桌面面板和文件传递

[最小托盘示例](examples/shelf/src/main.rt) 可以接收 Finder 文件并拖出。执行 `bin/build examples/shelf/src/main.rt build/shelf` 后运行 `build/shelf`。[桌面模块](src/desktop.rt) 封装 AppKit 与 Carbon。界面调用请放在主线程，每个进程选择 `run` 或 `run_panel` 运行一次。

| 接口 | 用法 |
| --- | --- |
| `desktop::Panel::new("tray.fill")`、`run_panel(window, options, &mut app)` | 跨桌面的单个半透明浮窗和菜单栏图标。用 `handle` 指定可拖动的逻辑矩形，`edge_width` 指定拖入唤起的右边缘宽度，`hot_key` 指定与 Control–Option 组合的虚拟键码 |
| `Panel.glass = true` | macOS 26 及以上用原生 [NSGlassEffectView](https://developer.apple.com/documentation/appkit/nsglasseffectview)，旧版回退到 NSVisualEffectView。画布背景需保留透明。 |
| `App::appearance()`、`Canvas.dark` | 返回 `desktop::Appearance` 的 System、Light 或 Dark。默认跟随系统，绘制时读取实际深浅色。 |
| `App::status_menu()`、`App::menu_action(id)` | 返回 `desktop::MenuItem` 列表，可包含操作、勾选项、分隔线和子菜单。主循环收到选中项的 ID。空列表沿用单击切换显隐。 |
| `desktop::popup_status_menu(at)`、`desktop::toggle_panel()` | 在画布逻辑坐标处弹出同一个菜单，或切换面板显隐。 |
| `App::edge_enabled()`、`desktop::prompt_with_buttons` | 保留阈值并动态启停边缘唤出，或指定本地化的确定和取消按钮文字。 |
| `desktop::show_panel()`、`desktop::hide_panel()` | 下一轮事件循环切换显隐。快捷键注册失败会收到 `Input::ShortcutUnavailable` |
| `App::accepts_files`、`App::desktop` | 返回 true 可接收 `Input::Files(Vec<String>)` 和 `Input::Hover`。面板通过 `Input::Command` 接收组合键，滚动事件返回垂直增量 |
| `Canvas::drag_files(area, paths)` | 每帧在逻辑矩形上注册仅复制的文件拖出区域，结果通过 `Input::DragEnded` 返回。源文件需要存在 |
| [`quicklook::show(&paths, index)`、`toggle`、`close`](src/quicklook.rt) | 主窗口可见时在主线程调用，传入绝对路径列表及从零开始的索引。无法打开时返回 false。[托盘示例](examples/shelf/src/main.rt) 演示如何绑定空格键（49）并过滤长按。 |
| `quicklook::is_visible()`、`quicklook::current_index()`、`App::preview_changed(index)` | 查询原生预览窗口状态或跟随选中项。空格和 Esc 关闭预览，方向键切换多文件列表。替换列表前先关闭预览。 |
| `App::double_click(point)` | 第二次鼠标抬起后的可选回调。 |
| `Canvas::file_thumbnail(area, path)` | 使用 ImageIO 按原比例和拍摄方向显示缩略图。按路径、修改时间、文件大小和分辨率在内存中缓存。非图片和解码失败的文件使用 Finder 图标。 |
| `Canvas::file_icon`、`Canvas::symbol` | 在矩形内绘制 Finder 文件图标或系统符号 |
| `desktop::paste()`、`desktop::copy_files(paths)` | 按需读取文件、PNG 数据、文字，或复制文件引用。测试可用 `with_clipboard(true, callback)` 创建隔离剪贴板 |
| `desktop::choose_files_at(prompt, folders_only, multiple, directory)` | 用 `Some(目录绝对路径)` 设置初始目录，传入 `None` 时使用系统默认位置。 |
| `desktop::choose_files(prompt, folders_only, multiple)`、`prompt`、`reveal`、`downloads` | 原生文件选择、文本输入、Finder 定位和下载目录查询 |
| `files::export(paths, directory, &job)` | 在后台线程处理大文件。[Export](src/files.rt) 支持 ZIP、编号副本和 JPEG 或 PNG 转换，使用绝对路径，返回输出路径或错误信息 |

[桌面测试](tests/desktop.rt) 涵盖隔离剪贴板、同名保护、图片转换、压缩包校验及失败场景。导出通过 Foundation、ImageIO 和 macOS 自带的 libarchive 在私有目录内进行。ZIP 不接受嵌套符号链接和特殊文件。导出会拒绝顶层符号链接、源目录内的目标和非法前缀，最终提交时禁止覆盖已有文件。

运行 `bin/test` 后，可在图形登录会话中运行[快速查看测试](tests/quicklook.rt)。测试会短暂打开原生预览面板，切换文件，并检查关闭后能否重新打开。

```sh
bin/build tests/quicklook.rt build/quicklook
build/quicklook "$PWD/README.md" "$PWD/build/probe.png"
```

## 截图、贴图与历史记录

应用逻辑使用 Open Rattle。框架以 [Rattle 接口](src/tools.rt) 封装 [Objective-C 系统调用和原生视图](native)。`bin/build` 将其编入随应用签名的动态库，调用方无需自行实现 AppKit 回调。以下操作在主线程执行。

| 接口 | 用法 |
| --- | --- |
| `tools::toast(message)` | 在鼠标所在屏幕上短暂显示提示，不抢焦点、不拦截点击。传入空字符串可提前关闭。 |
| `tools::capture(kind, output, chinese)` | 用户点击后发起。可选 `Capture::Area`、`Window`、`Display`。传入尚不存在的 PNG 绝对路径。只有发起截图才请求屏幕授权。 |
| `tools::annotate(input, output, chinese)` | 原生标注窗口，支持箭头、方框、画笔、文字、马赛克、裁剪、撤销与重做。写出新 PNG，保留原件。 |
| `tools::pin_image`、`pin_text` | 返回独立窗口 ID，0 表示失败。可用 `opacity`、`click_through`、`restore_pins`、`close_pins` 操作窗口，管理操作的 ID 为 0 时作用于全部。 |
| `tools::recognize(path)`、`sample_color()` | Vision 异步识别中英文，系统取色器返回 HEX 和 RGB。 |
| `tools::search`、`confirm`、`save_copy` | 搜索框、确认对话框和另存副本。 |
| `App::shortcuts()` | 对设置了 `hot_key` 的面板添加 Control–Option 组合键。返回虚拟键码与菜单命令 ID 对。 |
| `Clipboard::revision()`、`changed(&mut revision, excluded)` | 仅在得到用户同意后开始轮询。先取当前计数，跳过已有内容。私密标记和以逗号分隔的来源排除规则可能漏检。 |
| [`history::Store`](src/history.rt) | SQLite 存储。按数据流分别设置记录数和字节预算，支持收藏、过期、删除、按流清空。可用 `sandbox::application_support` 获取应用数据目录。 |

截图选区支持鼠标操作和 Esc 取消，不主动激活宿主应用。如需在全局快捷键截图后保留当前应用的焦点，可在主线程调用 `desktop::is_active()`，据此决定是否调用 `desktop::show_panel()`。

异步任务运行期间让 `frame_rate()` 返回正数，在 `Event::Tick` 中循环调用 `tools::poll()`，直到返回 `None`。消费 `Completion` 枚举中的结果、取消和错误。参见[示例](tests/tools.rt)。`bin/test` 使用测试图和独立剪贴板，不截取桌面。设置 `RK_CAPTURE_TEST=1` 可以用 ScreenCaptureKit 仅截取测试进程自己的贴图窗口。真实桌面授权、显示器选择和取色需在图形会话中另测。

### 本机文字识别

启动时调用 `tools::prewarm_ocr()`，用户选择图片后调用 `tools::recognize_with`。两者均异步执行。

```rust
use rattlekit::tools;
tools::prewarm_ocr();
tools::recognize_with(path, tools::OcrOptions {
    trim_margins: true,
    cache: true,
});
```

- 每个进程只用合成的中英文样本预热一次，不产生完成事件。预热期间提交的识别请求会在同一串行队列中等待。用 `tools::ocr_stage()` 查询当前阶段，包括空闲、预热、读取、检查边缘、识别和重试。通过 `tools::poll()` 收取 `Completion::Recognized(text)` 或 `RecognitionFailed`，命中缓存时也一样。
- 自动裁剪适用于 100 万至 1200 万像素的正向单帧图片。仅当去除纯色边缘并保留余量后能减少至少 35% 的面积时才会裁剪。裁剪后无结果或失败时自动尝试原图。对文字排版敏感时可调用原有的 `tools::recognize(path)`，始终使用原图且不缓存。
- 内存缓存按文件内容和裁剪选项区分结果，淘汰目标为 24 条、1 MiB。删除敏感历史时调用 `tools::clear_ocr_cache()`。尚未完成的任务仍会返回结果，但不会写入新缓存。

运行 `tests/ocr.sh` 测量预热、原图、裁剪和重复识别耗时。可追加图片路径，脚本会逐字比较优化前后的结果。

## 范围与致谢

可选择单画布 `run` 或多窗口 `windows::run`。原有桌面接口可同时显示多张贴图、截图选区和一个标注编辑器。自绘按钮尚无独立的辅助功能节点，暂不支持通用多文档窗口和 Metal 渲染。应用与库均为 Rattle 的 Rust 方言 .rt 源码，由 Rattle 编译。系统交互使用 Objective-C Runtime 和 C ABI，运行时使用工具链附带的系统适配代码。[验证说明](#从源码构建和验证)列出了证明范围。

[Objective-C 调用封装](src/objc.rt) 与 [窗口注册、消息循环](src/window.rt) 参考并改编自 [battle](https://github.com/midagedev/battle/tree/ea0f5a881ec3bcb64884e8881541bd3e983d556e) 的 MIT 代码。源代码保留 [许可及版权声明](NOTICE-battle.txt)，bin/app 会把声明放入应用资源。项目其余代码采用 [MIT 许可](LICENSE)。
