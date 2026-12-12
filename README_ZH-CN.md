# Facet

[English](README.md) | 简体中文

**Facet** 是一款基于 **hotd0g** 通道的 iOS 系统自定义工具。无需配对文件、无需 LocalDevVPN、无需越狱、无需 App Group —— 普通自签名证书装上即可使用。

> 按上游 hotd0g 支持范围，最低部署版本为 **iOS 16.0 – 27.3 RC**。

## 功能

- **钱包卡面（Wallet Card Face）**：
  - 扫描 `/private/var/mobile/Library/Passes/Cards` 中的 `.pkpass` 并展示缩略图。
  - 点击卡片进入二级详情页，支持大图预览、**更换卡面**、**还原原始卡面**及按时间查看/还原历史备份。
  - 选图后支持**单指拖动 + 双指缩放裁剪**（`1536×969`），边缘自动限位、九宫格辅助线，所见即所得输出同尺寸 PNG / PDF。
  - 写入前自动备份原始卡面并失效钱包缓存。（Apple Card / Apple Cash 为 Metal 实时渲染，无静态卡面。）
- **状态栏（Status Bar）**：
  - 自定义主/副卡运营商名称、蜂窝信号格数、时钟文字、电量百分比、Wi-Fi 格数。
  - iOS 27+ 自动写入二进制 `NSKeyedArchiver` 归档 `/var/mobile/Library/SpringBoard/StatusBarOverrides.archive`；旧版系统写入传统 `statusBarOverrides` 结构。
  - iOS 27+ 修改后可用 **NeoSpring** 立即生效；还原时会删除归档，请**立刻完整重启手机**（切勿先刷新 SpringBoard，否则 SpringBoard 会把 `systemstatusd` 内存里的旧覆盖重新写回磁盘）。
- **系统偏好开关（SpringBoard Tweaks）**：
  - 支持 `.GlobalPreferences.plist` 下的状态栏显示构建号、冻结时钟图标秒针、Metal 性能 HUD、配件开发者模式，写入/还原后通过 NeoSpring 生效。
  - iOS 27+ 自动隐藏内核沙盒不可写的 `com.apple.springboard.plist` 开关。
- **通话录音提示音（Call Recording Tones）**：
  - 将通话录音开始/结束提示音替换为静音文件，首次修改前自动备份，随时一键还原。
- **刷新 SpringBoard（NeoSpring）**：
  - 内置基于 WebKit 的 SpringBoard 刷新工具，移植自 [rooootdev/NeoSpring](https://github.com/rooootdev/neospring)。

## 构建

需要 Xcode 与 XcodeGen：

```sh
xcodegen generate
xcodebuild -project Facet.xcodeproj -scheme Facet -configuration Release \
  -sdk iphoneos ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build
```

## 开源协议与致谢

本项目采用 **GPL-3.0-only** 协议开源，详见 [LICENSE](LICENSE) 与 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
