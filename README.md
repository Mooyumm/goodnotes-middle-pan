# Goodnotes Middle Pan

让 Goodnotes for macOS 支持“按住鼠标中键拖动画布”。

这是一个轻量菜单栏工具，仅在 Goodnotes 位于前台时生效。它不会向
Goodnotes 注入代码，也不会读取或修改你的笔记。

> 非 Goodnotes 官方项目，与 Goodnotes Limited 无关联。

## 功能

- 按住鼠标中键拖动画布。
- 四档拖动速度。
- 一键反转拖动方向。
- 可从菜单栏临时停用。
- 仅匹配 Goodnotes 官方 macOS 应用，不影响其他软件。

## 安装

1. 在 GitHub Releases 下载最新的 zip 并解压。
2. 把 `Goodnotes 中键平移.app` 拖进“应用程序”文件夹。
3. 双击启动。如果 macOS 阻止打开，请右键点它并选择“打开”。
4. 首次运行时，在“系统设置 → 隐私与安全性 → 辅助功能”里开启权限。
5. 回到 Goodnotes，按住鼠标中键拖动画布。
6. 如果方向不符合习惯，点击菜单栏的手掌图标，开启“反转拖动方向”。

菜单栏还可以调整拖动速度、临时停用或退出工具。

## 系统要求

- macOS 11.3 或更高版本，支持 Apple 芯片和 Intel Mac。
- Goodnotes for macOS，Bundle ID 为 `com.goodnotesapp.x`。
- 带有可按下滚轮/中键的鼠标。

## 工作原理与隐私

工具通过 macOS 的事件接口监听中键拖动，并将其转换成连续的二维滚动事件。
它只会在 Goodnotes 位于前台时拦截中键。

macOS 要求此类鼠标事件监听取得“辅助功能”权限，因此首次运行会出现授权提示。
工具没有网络功能，不收集数据，也不会接触笔记内容。

## 从源码构建

在终端进入本目录后运行：

```sh
chmod +x build.sh
./build.sh
```

构建产物为本目录中的 `Goodnotes 中键平移.app`。

构建脚本只使用 macOS 自带的 Clang、AppKit 与 ApplicationServices，不需要安装
第三方依赖。

## 许可证

[MIT](LICENSE)
