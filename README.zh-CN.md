# RattleKit

[English](README.md) | **简体中文**

一个面向 Apple Silicon 的单窗口 Rattle 图形库。应用用 `use rattlekit::{App, Canvas, Event, Window, run};` 引用库。窗口和输入由 AppKit 提供，画布使用 CoreGraphics 与 AppKit 的文字绘制。无需 Swift、Rust 编译器、WebView 或 SDL。

[文件托盘 DropDock](https://github.com/KunPang1/RattleKit-demo/blob/main/apps/DropDock/README.zh-CN.md) · [游戏示例《星际邮差》](https://github.com/KunPang1/RattleKit-demo/blob/main/games/OrbitPost/README.zh-CN.md) · [最小交互示例](examples/hello/src/main.rt) · [MIT 许可](LICENSE)

## 跑通第一个窗口

在 Mac 图形登录会话中操作。需要 Apple 命令行工具、Python 3 和带完整标准库的 [rattle-mac 社区工具链](https://github.com/punnerud/rattle-mpe/releases/tag/rattle-native-aarch64-macos-2026-12-23c)。本项目在 macOS 27.4、Apple Silicon 和 2026-12-23c 版上测试。其他版本尚未实测。

若 rattle-mac 不在 PATH 中，请把 RATTLE_MAC 设为该脚本的绝对路径。也可使用同版本源码中的 `rattle/tools/rattle-mac/build.sh` 作为 RATTLE_MAC，并用 `RATTLE_BIN` 指定已安装的编译器绝对路径。

获取源码并运行测试

```sh
git clone https://github.com/KunPang1/RattleKit.git
cd RattleKit
bin/test
open build/Hello.app
```

点击按钮或按空格加一，按 Esc 退出。示例入口为 [main.rt](examples/hello/src/main.rt)。测试还会创建 [图形探针](tests/check.rt)，通过 AppKit 的视图缓存把第一帧写入 build/probe.png，并检查几何、色彩、非法窗口尺寸和可执行文件依赖。

## 在另一个工程中使用

假设两个项目并排放置。在你自己的工程中保存以下 src/main.rt 文件。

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

在该工程根目录执行

```sh
../RattleKit/bin/build src/main.rt build/Hello
../RattleKit/bin/app build/Hello build/Hello.app local.example.hello
open build/Hello.app
```

`bin/build` 在输出旁生成 .rk 构建目录。库与应用各自作为一个 Rattle crate 编译，无需复制源码到应用。入口文件名请使用不含空格的 main.rt。可选环境变量 RK_OBJECT 指定一个额外链接的 .o 文件绝对路径。独立使用时无需设置。应用名来自 .app 文件名，打包命令最后可以加一个 .icns 图标路径。打包使用本机临时签名，未公证。

已有 .crates 的工程可以直接加入一行 `rattlekit path/to/RattleKit/src/lib.rt std`，在应用的依赖列表加入 `rattlekit`，并把 bin 放到 PATH 前端、设置 `CC=rk-link` 后调用 rattle-mac。参考 [bin/build](bin/build) 和 [bin/rk-link](bin/rk-link)。

## 窗口和事件

- 实现 [App](src/window.rt) 的 event 与 draw，在主线程调用一次 run。Window::new 指定逻辑尺寸。默认允许缩放，设 resizable 为 false 可以关闭。缩放保留宽高比，指针坐标自动换算到逻辑画布。
- 原点在左上角，正 y 朝下。Resize 携带真实内容区的点尺寸。Down、Drag、Up、Move 携带逻辑坐标。Key 提供 macOS 硬件键码、Shift 和重复标记。键码 49 是空格，53 是 Esc。
- Tick 是从启动以来的单调秒数，在一批输入前更新。frame_rate 默认返回 0，仅随事件刷新。动画可返回 1 至 240，输入也会请求重绘。finished 返回 true 退出。
- snapshot(window, &mut app, "example.png") 替代 run，保存初始帧后返回。需图形登录会话。每个进程只初始化一次。返回值 0 表示成功，2 表示尺寸或线程非法，3 表示视图类注册失败，4 表示窗口创建失败，5 表示截图写入失败。
- play 播放系统命名音效。load_int 和 save_int 使用当前应用的 NSUserDefaults，缺失值为 0。请给每个应用使用独立的 bundle ID。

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

[桌面测试](tests/desktop.rt) 涵盖隔离剪贴板、同名保护、图片转换、压缩包校验及失败场景。导出时用系统工具和私有暂存目录，拒绝顶层符号链接、源目录内的目标和非法前缀，最终提交时禁止覆盖已有文件。

运行 `bin/test` 后，可在图形登录会话中运行[快速查看测试](tests/quicklook.rt)。测试会短暂打开原生预览面板，切换文件，并检查关闭后能否重新打开。

```sh
bin/build tests/quicklook.rt build/quicklook
build/quicklook "$PWD/README.md" "$PWD/build/probe.png"
```

## 范围与致谢

这是原生窗口与 2D 画布的第一版。按钮属于自绘图形，尚无独立的辅助功能节点。当前不包含多窗口、输入法编辑控件或 Metal 后端。应用与库均为 Rattle 的 Rust 方言 .rt 源码，由 Rattle 编译。系统交互使用 Objective-C Runtime 和 C ABI，运行时使用工具链附带的系统适配代码。GUI 构建未经过形式化证明。

[Objective-C 调用封装](src/objc.rt) 与 [窗口注册、消息循环](src/window.rt) 参考并改编自 [battle](https://github.com/midagedev/battle/tree/ea0f5a881ec3bcb64884e8881541bd3e983d556e) 的 MIT 代码。源代码保留 [许可及版权声明](NOTICE-battle.txt)，bin/app 会把声明放入应用资源。项目其余代码采用 [MIT 许可](LICENSE)。
