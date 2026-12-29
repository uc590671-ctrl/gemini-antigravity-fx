# 棱光 · macOS 应用启动特效

打开 Gemini、Antigravity、Antigravity IDE 或 ChatGPT 时，菜单栏里的 **Gemini & Antigravity FX** 会在桌面上播放一段透明动画。动画由 Swift 和 Metal 实时渲染，播放期间可以照常点击窗口。

**[下载 v2.2.0 · Apple 芯片 Mac](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/GeminiAntigravityFX-macOS-arm64.zip)** · [下载三款启动动画合辑](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/Prism-FX-2.2.mp4) · [所有版本](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases)

## 启动动画

| Gemini | Antigravity | ChatGPT |
| :---: | :---: | :---: |
| [![光带汇聚成四角星，手写 hello, Dede](Docs/Previews/gemini.webp)](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/Gemini-FX-2.2.mp4) | [![图标从光弧中升起，显示 Welcome home](Docs/Previews/antigravity.webp)](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/Antigravity-FX-2.2.mp4) | [![六束光带交织成结，显示你好，世界](Docs/Previews/chatgpt.webp)](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/ChatGPT-FX-2.2.mp4) |
| 星光汇聚 · 2.35 秒 | 悬浮光弧 · 2.45 秒 | 银青光结 · 2.45 秒 |
| [下载 Gemini 视频](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/Gemini-FX-2.2.mp4) | [下载 Antigravity 视频](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/Antigravity-FX-2.2.mp4) | [下载 ChatGPT 视频](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/ChatGPT-FX-2.2.mp4) |

点击动图可下载对应的 **1080p、60 fps MP4**。Antigravity IDE 使用同一款悬浮光弧动画。动图在文字写完后会短暂停留，视频按实际速度播放。演示使用深色背景，实际播放时可以看见自己的桌面。

表中时长包含问候语。关闭问候语后，每段动画缩短约 0.9 秒。

## 自定义问候语

点击菜单栏图标，选择「打开控制面板…」，在三张预览卡片下的 **问候语** 输入框里修改文字。输入后自动保存到本机。点击「预览登录问候」查看全屏效果，也可以在任一应用下点击「预览动画」。

三款启动动画和登录问候共用一行文字，支持中文、英文和混排。长句会自动缩小，短句更容易看清。上方三款演示分别展示默认的 `hello, Dede`、`Welcome home` 和 `你好，世界`。

- 自定义文字使用系统字体，随流光从左向右显现。默认问候语保留原来的连笔手写轨迹。
- 点击「恢复默认」，或清空后按回车，即可还原 `hello, Dede`。
- 如果只想看图标，关闭「在图标下方显示问候语」。登录问候单独控制。

## 登录问候

开启「登录时播放问候语」后，彩色笔尖会在登录 Mac 时写出问候语。下方展示默认手写动画。

<p align="center">
  <a href="https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/Login-Hello-FX-2.2.mp4"><img src="Docs/Previews/login.webp" width="420" alt="登录时手写 hello, Dede 的彩色动画"></a>
</p>

[下载登录问候视频 · 1080p MP4](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v2.2.0/Login-Hello-FX-2.2.mp4)

## 安装与升级

需要 macOS 14 或更新版本，以及支持 Metal 的 Mac。预编译包适用于 Apple 芯片。Intel Mac 可按下方说明在本机编译。

1. 下载并解压上方的 ZIP 文件。升级前，从菜单栏选择「退出特效监听」。
2. 将 `Gemini & Antigravity FX.app` 放进 `~/Applications`，打开应用。为兼容原来的登录项，程序文件名保持不变。
3. 在控制面板里点击任一应用的「预览动画」。选择右上角的「棱光」或「原版」，即可切换三款应用的风格。
4. 打开「应用启动时播放」。如需每次登录 Mac 后自动驻留，再打开「登录时启动」。

安装包使用本地临时签名，未经 Apple 公证。如果 macOS 阻止打开，可以从源码在本机编译。下载包的 SHA-256 为 `03025ac9b0368f1d439f19091d007bf7e4cfdfe0c8b7aab06832a06d82012eeb`。

## 触发与个性化

- **应用启动**　默认在应用启动时播放一次。若窗口已经在后台，可开启「切回应用时重播」。同一应用两次切回重播至少间隔 15 秒。
- **登录问候**　搭配「登录时启动」开启「登录时播放问候语」，每次登录 Mac 时会播放一次彩色问候动画。
- **背景**　亮色窗口上可以开启「轻微调暗背景」。浮层不接收鼠标事件，支持最高 120 fps。
- **ChatGPT 与 Codex**　部分桌面版本共用应用标识。监听器会结合应用文件名和显示名称识别 ChatGPT，避免打开 Codex 时误触发。

## 从源码编译

安装 Xcode 或 Xcode Command Line Tools 后，在终端运行以下命令。构建脚本自动使用当前架构，应用运行无需第三方依赖。

```sh
git clone https://github.com/uc590671-ctrl/gemini-antigravity-fx.git
cd gemini-antigravity-fx
./build.sh
open "Build/Gemini & Antigravity FX.app"
```

也可在仓库目录执行 `./install.sh`，编译并替换 `~/Applications` 中的同名应用。升级时请先退出旧版，再从安装位置打开新版。

## 命令行预览

```sh
APP_BIN="$HOME/Applications/Gemini & Antigravity FX.app/Contents/MacOS/GeminiAntigravityFX"

# 单次预览，播放完自动退出
"$APP_BIN" --preview gemini
"$APP_BIN" --preview antigravity
"$APP_BIN" --preview chatgpt
"$APP_BIN" --preview hello

# 静默驻留，按登录问候开关决定是否播放手写动画
"$APP_BIN" --silent --boot-hello
```

仅需静默驻留时使用 `--silent`。菜单栏里的「打开控制面板…」可随时恢复设置窗口。

## 渲染与测试

`Sources/Prism.swift` 定义棱光材质、光弧与银色笔触，`Sources/Knot.swift` 生成 ChatGPT 的六股光带。`Sources/Greeting.swift` 使用 Core Text 排版自定义文字，交给 Metal 渲染。`Sources/FXRenderer.swift` 负责时间控制和 Metal 渲染，`Sources/AppDelegate.swift` 负责启动监听。构建所需的曲面数据与预览图均已包含在 `Assets/` 中。

在仓库根目录执行以下命令，可离屏检查动画并导出 1080p、60 fps 的演示视频。请为视频指定尚不存在的输出文件。使用 `--gemini`、`--antigravity`、`--chatgpt` 或 `--hello` 可单独导出对应的演示。

```sh
./Tools/preview.sh
./Build/Preview --check
./Build/Preview --gemini --demo --movie "$PWD/Build/Gemini.mp4"
./Build/Preview --antigravity --demo --movie "$PWD/Build/Antigravity.mp4"
./Build/Preview --hello --movie "$PWD/Build/Login-Hello.mp4"
./Build/Preview --chatgpt --greeting "欢迎回来" --movie "$PWD/Build/ChatGPT.mp4"
./Build/Preview --demo --movie "$PWD/Build/Demo.mp4"
```

修改着色器后可用 `./Build/Preview --thumbs` 更新面板缩略图，再运行 `./build.sh` 打包。只有重新生成曲面数据时才需要 Python 3、NumPy 和 SciPy，脚本位于 `Tools/buildSurfaces.py`。

## 卸载

在控制面板关闭「登录时启动」，从菜单栏退出特效监听，再移除 `~/Applications/Gemini & Antigravity FX.app`。登录配置文件位于 `~/Library/LaunchAgents/com.dede.gemini-antigravity-fx.plist`。
