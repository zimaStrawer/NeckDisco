<div align="center">

<img src="./docs/assets/readme-hero.png" alt="NeckDisco 作品集封面，中央的手机显示四向寻声播放页。" width="100%" />

<p>
<a href="./README.md"><strong>简体中文</strong></a> · <a href="./README.en.md">English</a>
</p>

<p>
<img src="https://img.shields.io/badge/Platform-iOS%2026%2B-28636C?style=flat-square" alt="Platform: iOS 26+" /> &nbsp;
<img src="https://img.shields.io/badge/UI-SwiftUI-2D5771?style=flat-square" alt="UI: SwiftUI" /> &nbsp;
<img src="https://img.shields.io/badge/Audio-Spatial%20Audio-2B6456?style=flat-square" alt="Audio: Spatial Audio" />
</p>

<p><a href="https://github.com/zimaStrawer/NeckDisco/archive/refs/heads/main.zip"><strong>下载工程 ZIP</strong></a></p>

</div>

## 项目概述

基于空间音频技术打造的垂直类碎片化放松工具，对用户放松训练过程中的姿势进行引导，旨在缓解用户久坐肩颈不适、视觉疲劳与情绪焦虑。

## 本地体验

### 在 Mac 上用模拟器体验

1. 点击上方「下载工程 ZIP」，解压后用 Xcode 打开 `NeckDisco.xcodeproj`。建议使用 Xcode 27.2。
2. 在 Xcode 工具栏选择 `NeckDisco` scheme 和一个 iPhone 模拟器，按 `⌘R` 运行。若列表里没有模拟器，按 Xcode 提示安装 iOS 模拟器运行环境。
3. 在 App 中进入「今日声场 → 极光回声 → 开始放松」，即可试听音乐、查看四向声源提示和点阵球。

### 在 iPhone 上体验 AirPods 头部追踪

**头部追踪需要耳机通过陀螺仪等运动传感器提供姿态数据。** Apple 列出的动态头部追踪型号包括 **AirPods 3、AirPods 4（含主动降噪款）、AirPods 5、AirPods Pro 系列和 AirPods Max 系列**。NeckDisco 连接后会通过 Core Motion 检查耳机姿态数据是否可用。[Apple 支持的型号](https://support.apple.com/zh-cn/guide/airpods/dev00eb7e0a3/web) · [Core Motion 耳机姿态检测](https://developer.apple.com/documentation/coremotion/cmheadphonemotionmanager)

使用 AirPods 1、AirPods 2 或其他无法提供姿态数据的耳机时，仍可播放曲目和查看屏幕上的方向提示。

1. 将运行 iOS 26.0 或更高版本的 iPhone 连接到 Mac，按提示配对并开启开发者模式。
2. 在 `NeckDisco` target 的 **Signing & Capabilities** 中选择自己的 **Team**。首次使用可在 **Xcode → Settings → Apple Accounts** 登录后选择 **Personal Team**。如果 Bundle Identifier 不可用，换成自己的唯一标识。然后在工具栏选中 iPhone，按 `⌘R` 安装并运行。参见 [Apple 的 Xcode 运行指南](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)。
3. 戴上支持头部姿态的 AirPods，点「开始放松」，允许「运动与健身」访问，然后按提示面向正前方完成校准。

## 核心体验

- 在「今日声场」和「日常间奏」选择曲目，开始四向寻声练习，或试听单个方向。
- 用点阵球、方向高亮和头部角度读数查看练习状态。兼容耳机的姿态通过 CoreMotion 读取，声源通过 AVAudioEngine 实时渲染。
- 在「我的」查看本机保存的练习时长、历史记录与收藏。

## 项目文档

- [产品需求](docs/product.md)
- [界面设计与实现规范](docs/design.md)
- [AirPods 头部姿态与方向匹配](docs/01-AirPods头部姿态与方向匹配.md)
- [空间音频生成与实时渲染](docs/02-空间音频生成与实时渲染.md)

## 音乐来源

练习曲目使用 Kevin MacLeod（Incompetech）的音乐，已混缩为单声道并调整电平。参见 [CC BY 4.0 授权](https://creativecommons.org/licenses/by/4.0/)和[原曲来源](docs/02-空间音频生成与实时渲染.md#7-素材怎样生成)。
