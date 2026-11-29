# Global Caret

适用于 Windows 和 macOS 的文本输入光标叠加程序。视觉效果参考 [Woodfish Theme](https://github.com/woodfishhhh/Woodfish-Theme)：彩虹色光标、柔和光晕，以及移动时的短拖尾。本项目独立运行，没有复制 Woodfish Theme 的代码。

## Windows 下载和运行

1. 下载 [Windows x64 v0.3.2](https://github.com/ZQJ261710/global-caret/releases/download/v0.3.2/GlobalCaret-v0.3.2-win-x64.zip) 并解压。
2. 如果旧版正在运行，右键它的系统托盘图标并选择“退出”，再双击新版的 `GlobalCaret.exe`。发布包自带 .NET 10 运行时。

右键系统托盘图标可暂停或退出；双击图标可切换暂停状态。程序不会自动开机启动，也不会读取、保存或上传输入内容。

## macOS 预览版

macOS 13 或更新版本可从 [v0.3.1 预览版](https://github.com/ZQJ261710/global-caret/releases/tag/v0.3.1) 下载 `GlobalCaret-v0.3.1-macOS-universal.zip`。解压后将 `GlobalCaretMac.app` 放入“应用程序”，首次打开时在“系统设置 → 隐私与安全性 → 辅助功能”中允许它访问辅助功能。这个版本未经 Apple 公证；如果系统阻止首次打开，可在 Finder 中右键应用并选择“打开”。

移动光标时会出现逐渐收拢的带状拖尾。支持报告字符数的输入框在插入文字时会弹出一簇渐隐光点。方向键移动仅触发拖尾。

程序在菜单栏显示 `▏`。点击后可暂停、切换彩虹颜色或拖尾、打开辅助功能设置、退出；颜色和拖尾选择会保存。程序不会读取输入内容、联网发送数据或自动开机启动。

macOS 版通过辅助功能接口读取焦点控件的选区范围及边界，遇到密码框、非文本控件或接口失败时隐藏效果。部分浏览器、自绘编辑器和安全输入区域不会提供精确插入点，因此无法保证所有应用都显示。

## Windows 实现与适用范围

- Chrome 和 Edge 优先通过 Windows 辅助功能对象 `OBJID_CARET` 获取浏览器绘制的插入点。其他控件以及未提供该对象的浏览器会尝试 UI Automation 的 `TextPattern2` 和 `TextPattern`。传统控件还能回退到 Win32 原生光标。
- 只有成功查询焦点控件并确认它不是密码框时才显示效果；查询失败时隐藏。原生 `Edit` 密码样式也会被排除。
- 透明窗口只覆盖光标附近区域，随光标移动，并允许鼠标点击穿透。Windows 焦点和光标事件触发更新，低频轮询处理未发事件的编辑器。
- 使用每显示器 DPI 感知和物理像素坐标定位。某些自绘编辑器、游戏、独占全屏程序、管理员权限窗口和安全桌面可能不公开光标位置。

## 从源码构建 Windows 版

需要 Windows 和 [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0)：

```powershell
dotnet build .\GlobalCaret\GlobalCaret.csproj -c Release
dotnet run --project .\GlobalCaret\GlobalCaret.csproj -c Release
```

生成 Windows x64 独立单文件版本：

```powershell
dotnet publish .\GlobalCaret\GlobalCaret.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:PublishTrimmed=false -o .\GlobalCaret\publish
```

第三方组件 FlaUI 和 Interop.UIAutomationClient 的许可文件随发布包提供。

## 从源码构建 macOS 版

需要 Mac、Xcode 命令行工具及 Swift 5.9 或更新版本：

```bash
bash macOS/build-app.sh
```

脚本编译 Apple silicon 与 Intel 通用二进制，在 `macOS/dist/` 生成 `.app` 和 ZIP，并使用本机临时签名。正式分发如需消除 Gatekeeper 警告，还需要 Apple Developer 证书与公证。

## 验证

Windows v0.3.2 在 Chrome 和 Edge 上检查了单行、多行、富文本、空输入框，以及切换到密码框和按钮时的隐藏行为。可在浏览器打开[回归测试页](tests/windows/browser-caret.html)复查。macOS 版由 GitHub Actions 在 Mac 上编译和打包；跨应用光标位置及多显示器坐标仍需在真实 Mac 上验证。
