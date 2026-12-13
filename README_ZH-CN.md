<p align="center">
  <img src="Sources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="Facet" width="112" height="112">
</p>

<h1 align="center">Facet</h1>

<p align="center">
  <a href="https://github.com/huami1314/Facet/releases/latest"><img src="https://img.shields.io/badge/version-0.1.9-blue" alt="Version"></a>
  <a href="#下载"><img src="https://img.shields.io/badge/iOS-16.0%E2%80%9327.3%20RC-black?logo=apple" alt="Platform"></a>
  <a href="https://github.com/huami1314/Facet"><img src="https://img.shields.io/badge/Swift-SwiftUI-orange?logo=swift" alt="SwiftUI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-blue" alt="License"></a>
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README_ZH-CN.md">简体中文</a>
</p>

适用于 iPhone 的系统自定义工具：钱包卡面、自定义应用图标、应用红点角标、状态栏覆盖、原生相机开关、系统调整、通话录音静音、快捷指令与控制中心小组件。支持 **iOS 16.0–27.3 RC**。由 [huamidev](https://github.com/huami1314) 开发。

## 功能

| 分类 | 工具与选项 |
| --- | --- |
| 钱包卡面 | 扫描钱包卡片、二级详情页、交互式拖动与双指缩放裁剪（`1536×969`）、自动备份、历史备份与一键还原 |
| 自定义应用图标 | 扫描桌面应用、正方形拖动缩放裁剪、自动隐藏原应用并原地替换、单条或一键还原原始布局 |
| 应用红点角标 | 自定义任意 App 的桌面红点数字或文字，支持一键清除全部红点角标 |
| 状态栏 | 主/副卡运营商名称、网络制式（`5G` / `5GA` / `5G+` / `4G` / `LTE` / 卫星，iOS 27+）、蜂窝信号格数、时钟文字、电量百分比、Wi-Fi 格数、隐藏系统图标（VPN、定位、方向锁定、闹钟、静音铃铛、专注、蓝牙，iOS 27+）、一键还原 |
| 相机 | 已验证的原生相机隐藏开关（实时直方图、长焦画中画小窗、取景框专业参数指示器 / 快门速度 / 白平衡、前后双摄同时录像） |
| 系统调整 | 系统时间显示秒数（`HH:mm:ss`，日期与时间，不含状态栏）、状态栏显示构建号、冻结时钟图标秒针、Metal 性能 HUD、配件开发者模式 |
| 通话录音提示音 | 静音通话录音开始/结束提示音、自动备份与还原 |
| 快捷指令与控制中心 | 快捷指令动作（清空角标并注销、一键清除全部角标、清除单个应用角标、刷新 SpringBoard）与 iOS 18+ 控制中心小组件 |
| 刷新 SpringBoard | 内置 NeoSpring 刷新 |
| 诊断与多语言 | 内置运行日志；支持英文、简体中文、繁体中文 |

## 系统兼容说明

- **支持范围**：**iOS 16.0 – 27.3 RC**。
- **状态栏自动分流**：**iOS 16–26** 自动使用经典 `statusBarOverrides` 结构体；**iOS 27+** 自动使用 `StatusBarOverrides.archive`。
- **控制中心小组件**：需要 **iOS 18.0+**。

## 截图

<p align="center">
  <img src="docs/facet-tools.png" alt="工具" width="22%">
  <img src="docs/app-card-list.png" alt="钱包卡面" width="22%">
  <img src="docs/statusbar-page.png" alt="状态栏" width="22%">
  <img src="docs/facet-about.png" alt="关于" width="22%">
</p>

## 下载

请在 [Releases](https://github.com/huami1314/Facet/releases/latest) 下载 IPA，无需 App Group 或配对文件。

自签名时请确保 App 的 Bundle ID 与描述文件的 App ID 一致（或使用通配描述文件），也可以直接使用 SideStore、AltStore 或 LiveContainer 安装。

## 鸣谢

- [lostfnm / Simon Münch — hotd0g](https://github.com/lostfnm/hotd0g)
- [rooootdev — NeoSpring](https://github.com/rooootdev/neospring)
- [LinkPass888 — AirBeep](https://github.com/LinkPass888/AirBeep)
- [leminlimez — Nugget](https://github.com/leminlimez/Nugget)
