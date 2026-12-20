# Gemini & Antigravity FX — macOS 原生 Metal 启动与开机特效

基于 Swift + Metal 打造的 macOS 全透明桌面浮层动画应用（支持最高 120fps ProMotion，鼠标完全穿透、零第三方依赖）。

## 下载预编译版

- **[v1.0.0 — macOS Apple Silicon (arm64) 预编译包](https://github.com/uc590671-ctrl/gemini-antigravity-fx/releases/download/v1.0.0/GeminiAntigravityFX-macOS-arm64.zip)**（约 3.9 MB）
  - SHA-256：`9f1ca6cef8c890cf8325d5aab2e422004c6c424e1fbf2415eb881e2c200e24f6`
  - 下载解压后，将 `Gemini & Antigravity FX.app` 放到 `~/Applications`；若首次打开提示“无法验证开发者”，请先按[常见问题](#常见问题排查)解除隔离属性。Intel Mac 请使用下方源码自行编译。

## 功能亮点

- **Gemini 启动特效**：四色星芒汇聚 + 粒子爆发动画。
- **Antigravity 启动特效**：反重力升空光效 + 粒子动画。
- **Apple 风格手写「hello, Dede」**：基于 Catmull-Rom 样条曲线的 GPU 可变宽度流光连笔手写 + 笔尖星芒粒子，致敬经典 Mac 开机动画。
- **自动监听触发**：驻留菜单栏，在从 Dock、聚焦搜索（Spotlight）或启动台打开 `Gemini` / `Antigravity` 时自动触发全屏透明特效。
- **开机自启与登录问候**：一键注册 macOS `LaunchAgent` 实现开机静默驻留，并可选在每次登录桌面时播放一次手写问候动画。
- **毛玻璃控制面板**：菜单栏图标点击可随时预览特效、打开对应应用、切换柔光微暗背景聚焦与开机自启选项。

---

## 环境要求

- **操作系统**：macOS 14.0 (Sonoma) 及以上
- **芯片架构**：Apple Silicon (`arm64`) 或 Intel (`x86_64`，脚本自动识别当前本机架构)
- **编译工具**：Xcode Command Line Tools（需包含 `swiftc` 与 `codesign`）

如未安装命令行工具，可先执行：

```bash
xcode-select --install
```

---

## 快速部署与安装

首次从 GitHub 获取时，先克隆仓库并进入目录：

```bash
git clone https://github.com/uc590671-ctrl/gemini-antigravity-fx.git
cd gemini-antigravity-fx
```

### 方式一：一键编译并安装到 `~/Applications`（推荐）

```bash
chmod +x build.sh install.sh
./install.sh
```

脚本会自动完成：
1. 调用 `swiftc -O` 编译原生 Swift + Metal 可执行文件（无第三方依赖）；
2. 打包图标与 SDF / Albedo 纹理资源到 `Build/Gemini & Antigravity FX.app`；
3. 执行本地 Ad-hoc 签名；
4. 安装到 `~/Applications/Gemini & Antigravity FX.app` 并自动启动控制面板。

### 方式二：仅本地编译

```bash
chmod +x build.sh
./build.sh
open "Build/Gemini & Antigravity FX.app"
```

### 开启开机自动静默驻留 / 开机手写问候

安装并打开应用后：
- 在控制面板中打开 **「Mac 开机自动在菜单栏静默驻留」**（应用会自动向 `~/Library/LaunchAgents/com.dede.gemini-antigravity-fx.plist` 写入启动项，自动指向当前 `.app` 路径，无需手动改路径）。
- 如希望每次开机登录桌面都自动播放手写动画，同时打开 **「Mac 开机登录时顺便写一次『hello, Dede』」**。

---

## 命令行启动参数

可直接通过终端测试或集成到其他脚本：

```bash
APP_BIN="$HOME/Applications/Gemini & Antigravity FX.app/Contents/MacOS/GeminiAntigravityFX"

# 静默启动（仅驻留菜单栏，不弹出控制面板）
"$APP_BIN" --silent

# 静默启动并在登录时播放开机问候
"$APP_BIN" --silent --boot-hello

# 单次预览指定特效（播放完自动退出）
"$APP_BIN" --preview gemini
"$APP_BIN" --preview antigravity
"$APP_BIN" --preview hello
```

---

## 项目目录结构

```text
.
├── Assets/                        # 图标、Albedo 贴图与 RGBA16F SDF 距离场资源
│   ├── AppIcon.icns
│   ├── AppIcon_1024.png
│   ├── AppIcon.iconset/
│   ├── gemini_albedo.png
│   ├── gemini_color.png
│   ├── gemini_sdf_rgba16f.bin
│   ├── antigravity_albedo.png
│   ├── antigravity_color.png
│   └── antigravity_sdf_rgba16f.bin
├── Sources/
│   ├── main.swift                 # 入口与命令行参数解析
│   ├── AppDelegate.swift          # 菜单栏常驻、NSWorkspace 应用启动监听
│   ├── ControlPanel.swift         # 毛玻璃预览与设置控制面板
│   ├── OverlayController.swift    # 全透明鼠标穿透 Metal 浮层窗口管理
│   ├── FXRenderer.swift           # Metal 渲染管线、粒子与纹理加载
│   ├── Shaders.swift              # 内嵌 Metal Shader 源码
│   ├── CalligraphyPath.swift      # Apple 风格连笔手写轨迹生成器
│   └── Settings.swift             # UserDefaults 配置与 LaunchAgent 管理
├── Info.plist                     # macOS App Bundle 元数据
├── build.sh                       # 零依赖本地编译打包脚本
├── install.sh                     # 一键编译并安装到 ~/Applications
└── README.md
```

---

## 常见问题排查

1. **首次打开提示“无法验证开发者”**：
   - 本地自行运行 `./build.sh` 编译会自动进行本机 ad-hoc 签名，通常可直接运行。
   - 若直接下载他人编译好的 `.app`，可在终端解除隔离属性后再打开：
     ```bash
     xattr -dr com.apple.quarantine "$HOME/Applications/Gemini & Antigravity FX.app"
     ```
2. **启动 Gemini / Antigravity 未触发特效**：
   - 请确认菜单栏图标已运行且「监听打开自动触发特效」已开启；
   - 默认在应用冷启动时触发；若希望应用从后台切回前台也触发，可在控制面板开启「从后台重新切回前台时也触发」（冷却 15 秒）。
3. **卸载方法**：
   - 在菜单栏关闭「开机自动静默驻留」后退出应用，再删除 `~/Applications/Gemini & Antigravity FX.app`（以及如仍存在的 `~/Library/LaunchAgents/com.dede.gemini-antigravity-fx.plist`）。
