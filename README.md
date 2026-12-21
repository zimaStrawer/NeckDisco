<div align="center">

<img src="./docs/assets/readme-hero.jpg" alt="NeckDisco · 跟着空间音频放松肩颈。右侧是四向寻声播放页。" width="100%" />

<p>
<a href="./README.md"><strong>简体中文</strong></a> · <a href="./README.en.md">English</a>
</p>

<p>
<img src="https://img.shields.io/badge/Platform-iOS%2026%2B-28636C?style=flat-square" alt="Platform: iOS 26+" /> &nbsp;
<img src="https://img.shields.io/badge/UI-SwiftUI-2D5771?style=flat-square" alt="UI: SwiftUI" /> &nbsp;
<img src="https://img.shields.io/badge/Audio-Spatial%20Audio-2B6456?style=flat-square" alt="Audio: Spatial Audio" />
</p>

</div>

## 项目概述

NeckDisco 是一款为工位短休设计的 iOS 应用。戴上兼容的 AirPods，面向正前方完成校准，再跟着在上、右、下、左之间移动的空间声源轻轻活动肩颈。跟上声源时，应用会播放一声短提示音。

## 核心体验

- 在「今日声场」和「日常间奏」选择曲目，开始四向寻声练习，或试听单个方向。
- 用点阵球、方向高亮和头部角度读数查看练习状态。兼容耳机的姿态通过 CoreMotion 读取，声源通过 AVAudioEngine 实时渲染。
- 在「我的」查看本机保存的练习时长、历史记录与收藏。

## 运行项目

1. 使用 Xcode 27.2 打开 `NeckDisco.xcodeproj`，选择 `NeckDisco` scheme。最低部署版本为 iOS 26.0。
2. 选择 iOS 模拟器并运行，可浏览界面与播放音频。
3. 在 iPhone 上运行时，在 Xcode 的 Signing & Capabilities 中选择自己的开发团队，并按需调整 Bundle Identifier。连接支持头部姿态的 AirPods，按应用提示授予运动权限并完成校准。

模拟器构建和姿态匹配逻辑检查已通过。系统自动头追与 CoreMotion 的参考方向是否一致，以及上下方向的听辨效果，仍待真机验收。

以下命令可在 macOS 上运行姿态匹配检查。

```sh
check_dir=$(mktemp -d -t neckdisco-alignment)
swiftc NeckDisco/SessionPath.swift Tests/AlignmentChecks.swift -o "$check_dir/alignment-checks" \
  && "$check_dir/alignment-checks"
```

## 项目文档

- [产品需求](docs/product.md)
- [界面设计与实现规范](docs/design.md)
- [AirPods 头部姿态与方向匹配](docs/01-AirPods头部姿态与方向匹配.md)
- [空间音频生成与实时渲染](docs/02-空间音频生成与实时渲染.md)

## 音乐来源

练习曲目使用 Kevin MacLeod（Incompetech）的音乐，已混缩为单声道并调整电平。参见 [CC BY 4.0 授权](https://creativecommons.org/licenses/by/4.0/)和[原曲来源](docs/02-空间音频生成与实时渲染.md#7-素材怎样生成)。
