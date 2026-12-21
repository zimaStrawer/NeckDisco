<div align="center">

<img src="./docs/assets/readme-hero.png" alt="NeckDisco portfolio cover showing the four-direction spatial audio player on a phone." width="100%" />

<p>
<a href="./README.md">简体中文</a> · <a href="./README.en.md"><strong>English</strong></a>
</p>

<p>
<img src="https://img.shields.io/badge/Platform-iOS%2026%2B-28636C?style=flat-square" alt="Platform: iOS 26+" /> &nbsp;
<img src="https://img.shields.io/badge/UI-SwiftUI-2D5771?style=flat-square" alt="UI: SwiftUI" /> &nbsp;
<img src="https://img.shields.io/badge/Audio-Spatial%20Audio-2B6456?style=flat-square" alt="Audio: Spatial Audio" />
</p>

<p><a href="https://github.com/zimaStrawer/NeckDisco/archive/refs/heads/main.zip"><strong>Download Project ZIP</strong></a></p>

</div>

## About NeckDisco

NeckDisco uses spatial audio to guide posture during short relaxation exercises. It aims to ease neck and shoulder discomfort, eye strain, and anxiety associated with sitting for long periods.

## Try it locally

### On a Mac with Simulator

1. Click **Download Project ZIP** above, unzip it, and open `NeckDisco.xcodeproj` in Xcode. Xcode 27.2 is recommended.
2. In the Xcode toolbar, select the `NeckDisco` scheme and an iPhone simulator, then press `⌘R`. If no simulator is listed, follow Xcode’s prompt to install an iOS simulator runtime.
3. In the app, go to **今日声场** (Today’s soundscapes) → **极光回声** (Aurora Echo) → **开始放松** (Start) to hear the music and see the four-direction cues and dot sphere.

### On an iPhone with AirPods head tracking

**Head tracking requires the headphones to provide head pose data from motion sensors such as a gyroscope.** Apple lists **AirPods 3, AirPods 4 (including the Active Noise Cancellation model), AirPods 5, AirPods Pro, and AirPods Max** as supporting dynamic head tracking. NeckDisco uses Core Motion to check whether pose data is available after you connect. [Apple’s compatible models](https://support.apple.com/en-euro/guide/airpods/dev00eb7e0a3/27/web/27) · [Core Motion headphone motion detection](https://developer.apple.com/documentation/coremotion/cmheadphonemotionmanager)

AirPods 1, AirPods 2, and other headphones that cannot provide head pose data can still play tracks while the app shows direction cues on screen.

1. Connect an iPhone running iOS 26.0 or later to your Mac. Follow the prompts to pair the device and turn on Developer Mode.
2. In the `NeckDisco` target’s **Signing & Capabilities** settings, select your **Team**. If you’re setting up signing for the first time, sign in under **Xcode → Settings → Apple Accounts** and select your **Personal Team**. If the bundle identifier is unavailable, use a unique one. Select your iPhone in the toolbar and press `⌘R` to install and run the app. See [Apple’s Xcode run guide](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices).
3. Put on AirPods that support headphone motion, tap **开始放松** (Start), grant Motion & Fitness access, and face straight ahead as prompted to calibrate.

## What you can do

- Pick a track for a four-direction exercise or preview one direction at a time.
- Follow the dot sphere, highlighted directions, and head angle readouts. Core Motion reads head pose from compatible AirPods, and AVAudioEngine renders the sound source in real time.
- Review your practice time, history, and favorites. The app stores them on your device.

## Project documentation in Chinese

- [Product requirements](docs/product.md)
- [Interface design and implementation](docs/design.md)
- [AirPods head pose and direction matching](docs/01-AirPods头部姿态与方向匹配.md)
- [Spatial audio and real-time rendering](docs/02-空间音频生成与实时渲染.md)

## Music credits

Practice tracks use music by Kevin MacLeod (Incompetech), mixed to mono and adjusted for level. See the [CC BY 4.0 license](https://creativecommons.org/licenses/by/4.0/) and [original track credits](docs/02-空间音频生成与实时渲染.md#7-素材怎样生成).
