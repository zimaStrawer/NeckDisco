<div align="center">

<img src="./docs/assets/readme-hero.jpg" alt="NeckDisco · Relax your neck and shoulders with spatial audio. The four-direction player appears on the right." width="100%" />

<p>
<a href="./README.md">简体中文</a> · <a href="./README.en.md"><strong>English</strong></a>
</p>

<p>
<img src="https://img.shields.io/badge/Platform-iOS%2026%2B-28636C?style=flat-square" alt="Platform: iOS 26+" /> &nbsp;
<img src="https://img.shields.io/badge/UI-SwiftUI-2D5771?style=flat-square" alt="UI: SwiftUI" /> &nbsp;
<img src="https://img.shields.io/badge/Audio-Spatial%20Audio-2B6456?style=flat-square" alt="Audio: Spatial Audio" />
</p>

</div>

## About NeckDisco

NeckDisco is an iOS app designed for short desk breaks. Put on compatible AirPods and face forward to calibrate. Then gently move your head and neck as a spatial sound moves up, right, down, and left. A short tone confirms when you turn toward the sound.

## What you can do

- Pick a track for a four-direction exercise or preview one direction at a time.
- Follow the dot sphere, highlighted directions, and head angle readouts. Core Motion reads head pose from compatible AirPods, and AVAudioEngine renders the sound source in real time.
- Review your practice time, history, and favorites. The app stores them on your device.

## Run the project

1. Open `NeckDisco.xcodeproj` in Xcode 27.2 and select the `NeckDisco` scheme. The minimum deployment target is iOS 26.0.
2. Run on an iOS simulator to explore the interface and play audio.
3. To run on an iPhone, select your development team in Signing & Capabilities and change the bundle identifier if needed. Connect AirPods that support headphone motion, grant Motion & Fitness access when prompted, and follow the calibration instructions.

The simulator build and head-pose alignment checks have passed. Device testing is still needed to confirm that system audio head tracking and Core Motion use consistent reference directions and that listeners can distinguish sounds above and below them.

Run the alignment checks on macOS with the following commands.

```sh
check_dir=$(mktemp -d -t neckdisco-alignment)
swiftc NeckDisco/SessionPath.swift Tests/AlignmentChecks.swift -o "$check_dir/alignment-checks" \
  && "$check_dir/alignment-checks"
```

## Project documentation in Chinese

- [Product requirements](docs/product.md)
- [Interface design and implementation](docs/design.md)
- [AirPods head pose and direction matching](docs/01-AirPods头部姿态与方向匹配.md)
- [Spatial audio and real-time rendering](docs/02-空间音频生成与实时渲染.md)

## Music credits

Practice tracks use music by Kevin MacLeod (Incompetech), mixed to mono and adjusted for level. See the [CC BY 4.0 license](https://creativecommons.org/licenses/by/4.0/) and [original track credits](docs/02-空间音频生成与实时渲染.md#7-素材怎样生成).
