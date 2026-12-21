# NeckDisco 技术调研 01｜AirPods 头部姿态与方向匹配

调研日期：2026-12-02  
目标：在存量项目基础上实现核心播放页的最小可用版本。  
核验环境：Xcode 27.2（27B52）、iPhoneOS 27.2 SDK；关键 API 已按 iOS 26.0 编译目标完成类型检查。  
状态：MVP 已接入播放页。签名、兼容耳机上的运行行为、空间听感与参考坐标一致性尚未真机验收。

## 1. 结论与首版决策

1. **2022 年的 CoreMotion 路线仍可沿用。** `CMHeadphoneMotionManager` 自 iOS 14 可用，当前 SDK 仍提供耳机姿态订阅接口；本次检查的声明未标记废弃。[M1]
2. **音频头追已有更新：iOS 18 起可交给系统自动处理。** `AVAudioEnvironmentNode.isListenerHeadTrackingEnabled` 配合 Head Pose entitlement，为兼容 AirPods 启用自动听者朝向更新。它是相对 2022 年方案最值得采用的变化。[M2][M3]
3. **两条链路分工：系统音频头追负责“怎么听”，CoreMotion 负责“是否对准”。** 原生音频开启时，不再每帧把同一份耳机姿态写回听者朝向。
4. **正式练习的声源由曲目进度驱动。** 声源依次在四个方位停留，每次停留可收到一次确认，整轮随音频结束。方向试听使用固定位置。
5. **先验证两条链路是否采用一致的参考方向。** 公开文档没有给出可直接套用的“原生音频坐标 → CoreMotion 校准坐标”转换契约。不能仅凭两个 API 都能启动，就宣称闭环正确。

首版建议最低系统为 **iOS 26**，以匹配已选定的 SwiftUI Liquid Glass 界面；这属于项目范围决策，不是 CoreMotion 或原生音频头追本身要求 iOS 26。若以后需要支持 iOS 18–25，应独立增加界面降级；暂不为 2022 年系统版本增加兼容分支。

## 2. 本次检查范围与存量项目的边界

本次读取了 `文稿/NeckDisco` 中的 `TrainingSession.swift`、`SpatialAudioService.swift`、`SessionPath.swift` 和 `TrainingView.swift`。这些是本轮对话创建的 2026 年原型，**不能据此认定已经审查过 2022 年原工程**。当前工作目录及本次文件检索中未定位到可确认的 2022 年原始源码。

| 接入本次 MVP 前的原型实现 | 与本次目标的差异 | 后续处理 |
| --- | --- | --- |
| `SessionPath.azimuth(at:)` 随时间移动声源 | 用户这次要求目标期间声源固定 | 改为 Target 序列，每个目标保持固定位置 |
| 仅处理 yaw，音频 pitch/roll 固定为 0 | 不覆盖抬头、低头与组合方向 | 改为完整姿态到朝向向量的映射 |
| 使用 CoreMotion 手动更新音频听者 yaw | 不是本次优先选择的系统自动头追 | 新增原生模式；保留手动模式用于验证与回退 |
| `isAligned` 只比较水平角差 | 没有连续保持、目标级去重和三维方向误差 | 使用方向夹角与状态机 |
| UI 显示“已朝向声音”，有状态切换触觉 | 还没有达标提示音闭环 | 增加独立、只触发一次的成功提示音 |

后续拿到 2022 年源码后，先检查其实际使用的是 `CMHeadphoneMotionManager`、`CMMotionManager`、SceneKit 音频、AVAudioEngine 还是其他实现，再决定迁移点。不要直接用当前原型覆盖旧工程。

## 3. 2026 年可用 API 与权限

| API / 配置 | 首版职责 | 核验结论 |
| --- | --- | --- |
| `CMHeadphoneMotionManager` | 管理耳机运动服务 | iOS 14 起可用；当前仍可用 [M1] |
| `authorizationStatus()` | 读取运动授权状态 | 当前存在；未授权与无设备要分别处理 [M4] |
| `isDeviceMotionAvailable` | 检查是否具备耳机运动数据能力 | 以运行时结果为准，不按蓝牙名称推断 |
| `startDeviceMotionUpdates(to:withHandler:)` | 获取 `CMDeviceMotion` | 当前签名仍存在；回调有数据或错误 |
| `CMDeviceMotion.attitude` | 获取融合后的旋转姿态 | 支持 quaternion、rotationMatrix、yaw/pitch/roll |
| `CMDeviceMotion.rotationRate` | 判断头部是否仍在快速运动 | 可作稳定性判断输入，不等同原始陀螺仪流 |
| `CMDeviceMotion.timestamp` | 样本有效时刻 | 开机以来的秒数，适合单调时间差计算 [M5] |
| `startConnectionStatusUpdates()` + delegate | 等待连接与响应断开 | 当前可用；本机头文件说明可在请求姿态前订阅 |
| `NSMotionUsageDescription` | 用户可理解的运动权限用途 | 使用前必须配置，缺失可能导致崩溃 [M1] |
| `isListenerHeadTrackingEnabled` | 系统自动更新音频听者朝向 | iOS 18 起；本机 SDK 声明确认 [M2] |
| `com.apple.developer.coremotion.head-pose` | 允许系统音频头追 | Head Pose capability 对应 entitlement [M3] |

### 3.1 三种权限不要混在一起

- **CoreMotion 的用户授权**：读取耳机运动数据，用于 App 的匹配判定。
- **Head Pose capability / entitlement**：允许音频框架自动采用头部姿态，不能用 Info.plist 文案代替。
- **Personalized Spatial Audio profile access**：可选的个性化空间音频能力，详见文档 02；不是读取 CoreMotion 的开关。

Head Pose 要同时检查 target 的 Signing & Capabilities、实际签名后的 entitlement 和真机运行结果。仅创建一个 `.entitlements` 文件，不代表签名配置已经正确。当前开发团队能否签出相应能力，需要实机验证，不预先假定。

个人开发团队签名的真机 Debug 构建使用校准姿态驱动，仍通过 `CMHeadphoneMotionManager` 接收真实耳机姿态。该构建可以验证授权、采样、四元数和手动驱动的空间听感。原生自动头追在具备 Head Pose 的发行配置中另行验证。

MVP 不录音、不使用相机，因此不为这个核心闭环申请麦克风或相机权限。与 Apple Music 会员、Xcode 内置 AI Agent 是否可用没有功能依赖。

### 3.2 能力检测与降级

以“运动授权 + 可用性 + 收到新鲜样本 + 音频输出路由”共同判断是否可开始训练。`isListenerHeadTrackingEnabled == true` 只说明启用请求，不足以单独证明实际头追正在正常渲染。

没有兼容耳机时可以播放曲目，页面说明当前缺少姿态；仅在收到有效姿态并完成校准后才显示读数、判定达标和播放确认音。方向试听仍可在详情页单独启动。模拟器可验页面、音频图和状态流，AirPods 头追使用真机验证。

## 4. 推荐架构：渲染与评分分开

```mermaid
flowchart TB
    T["当前声源位置"] --> A["原生空间音频渲染"]
    T --> M["三维方向匹配"]
    H["兼容 AirPods 的头部运动"] --> A
    H --> C["CoreMotion 姿态服务"]
    C --> M
    M --> F["单次提示音与文字反馈"]
```

| 模块 | 输入 | 输出 / 约束 |
| --- | --- | --- |
| `HeadPoseService` | CoreMotion 样本、授权与连接事件 | 有时间戳的姿态、数据新鲜度、连接状态 |
| `CoordinateMapper` | 耳机姿态、校准基准、轴转换 | 统一场景坐标中的头部 forward/up |
| `SpatialAudioService` | 单声道素材、目标位置、头追模式 | 沿曲目轨迹移动的空间化声音 |
| `AlignmentEvaluator` | 目标方位、校准后头部朝向、样本时间 | 主轴方向匹配、持续时间、一次性达标事件 |
| `TrainingSession` | 用户操作与以上事件 | 目标 ID、页面状态、播放 / 暂停 / 完成 |

### 4.1 原生模式：首选，需通过参考方向验证

- AVAudioEnvironmentNode 打开自动头追；正式练习的源位置按播放器时钟更新。
- CoreMotion 仅供匹配、状态显示和记录，不把每帧姿态再次写回音频听者。
- 同时使用两个服务的可用性、稳定性与相互影响，需要真机确认。

### 4.2 手动模式：对照与可控回退

- 关闭自动头追。
- 用经过校准和轴转换的同一份 CoreMotion 姿态，同时驱动 `listenerVectorOrientation` 与匹配判定。[M6]
- 它仍使用 Apple 原生空间音频渲染，只是朝向更新由 App 管理。
- 原生模式若无法稳定对齐坐标或存在不能控制的参考方向变化，先用此模式验证产品闭环；不能把它标为系统自动头追已经验收。

两种模式必须互斥。不能为“效果更强”同时打开自动头追又逐帧施加同一份姿态，否则可能重复旋转。

## 5. 坐标、校准与真正的“对准”

### 5.1 首版定义的是会话内虚拟空间

采用右手场景坐标：`+X` 为右、`+Y` 为上、前方为 `-Z`；听者位置固定在原点。AVAudioEnvironmentNode 的默认 forward/up 分别为 `(0,0,-1)` 与 `(0,1,0)`。[M6]

声源轨迹使用校准后的会话坐标，由曲目时间决定。方向试听使用同一坐标系中的四个固定位置。

### 5.2 先统一轴，再进行匹配

CoreMotion 与 AVAudio 的轴定义、旋转方向、角度单位不能直接假定相同。本机头文件确认：`CMAttitude` 欧拉角为弧度，`AVAudio3DAngularOrientation` 为度。原型中的“只把 yaw 取负”不能替代三维坐标映射。

实现顺序：

1. 读取 quaternion / rotationMatrix，按明确的矩阵方向约定转换坐标。
2. 校准时记录面向正前方的参考姿态；对参考对象做拷贝，避免后续原地修改。
3. 用参考姿态求相对旋转。`multiply(byInverseOf:)` 是原地改变接收对象的方法，使用时必须保留原始参考。[M7]
4. 将“耳机的面朝前方向”映射到统一场景，得到归一化 forward 向量。
5. 用左、右、上、下及组合动作验证映射；不要仅凭欧拉角正负号推断正确。

当前 `HeadPose` 采用列向量与局部到世界的四元数约定。保持平稳 500 ms 后保存参考四元数，用 `reference.inverse * current` 求相对旋转，并把四元数转入共享场景坐标。头部朝向和上方向从同一四元数派生。点阵球用朝向向量的水平和垂直分量移动疏点区，位移随点到外缘的距离平滑衰减，点的椭圆尺寸随局部间距变化。合成旋转可核验公式与程序符号，实际佩戴时的方向仍需执行第 8 节的 P0 实验。

播放设置可显式建立正前方基准。收到首个有效耳机样本后，播放语音提示并预留 2.5 秒，随后要求角速度连续 500 ms 不超过 5°/s。成功后使用该段结束时的四元数。待机校准通过同一耳机姿态流交接给训练，断连、数据过期或进入后台时清除基准。校准期间不累计训练时长或判定目标。

### 5.3 自动音频参考系是首项实验门槛

以下问题目前未由已核实的公开文档给出足够契约，需要 P0 实验解决：

- 音频自动头追的参考方向如何建立，是否随用户姿态或输出路由变化。
- App 的“重新校准”如何同时对齐音频场景和 CoreMotion 评分基准。
- 自动模式中 `listenerVectorOrientation` 的读取是否包含真实自动旋转，不能预先当作传感器数据来源。
- 静止保持 20–30 秒、转动手机、重新佩戴耳机后，参考方向是否变化。

若发生参考方向改变，应暂停当前目标、失效旧保持进度并重新校准，而不是把偏差解释为用户做错。

### 5.4 匹配头部的主要动作方向

根据相对校准四元数得到头部前向，从前向派生俯仰角和水平转角。上、下按带符号的俯仰角判断，左、右按带符号的水平转角判断。开始匹配时，指定轴向的角度需占主导并达到最小幅度。判定限制在正前方所在半球，侧倾不参与计分。

**测量边界**：耳机测到的是头部方向，不能区分“只转头”和“上半身一起转”，不能据此声称测量了真实颈椎活动度或治疗效果。

## 6. 达标逻辑与提示音

以下数值均为**首轮交互实验的可配置工程初值**，不是医学动作处方或已验证的最佳参数。

| 参数 | 建议初值 | 用途 |
| --- | --- | --- |
| 水平目标角 | 左右各约 25° | 首版实验范围，允许按舒适度缩小 |
| 垂直目标角 | 抬头 +25°、低头 −20° | 必须单独做听感验证 |
| 进入阈值 | 指定方向 ≥ 8° 且角度不小于另一轴绝对值 | 开始累计保持时间 |
| 退出阈值 | 指定方向 < 6° 或小于另一轴绝对值的 80% | 形成迟滞，减少边界抖动 |
| 达标保持 | 连续 200 ms | 过滤瞬时误触，校准仍保持 500 ms |
| 样本间隙上限 | 250 ms | 超过则清除保持进度；真机后调整 |
| 确认状态时长 | 最多 1.2 秒 | 显示确认文字，进入下一个高亮方位时切回动作提示 |

声源停留时累计主轴方向匹配的持续时间。声源在方位间移动时暂停判定。轨迹在 `SessionPath.source` 定义，主轴匹配和保持时序在 `AlignmentEvaluator` 定义。

保持计时用有效样本的单调时间差，不能把回调次数直接换算为毫秒。`timestamp` 与墙上时钟 `Date` 不属于同一时间基准，不能直接相减。[M5]

状态建议：

```mermaid
flowchart TB
    R["准备与连接检查"] --> C["正前方校准"]
    C --> S["跟随移动声源"]
    S --> H["连续稳定保持"]
    H -->|"离开阈值或样本中断"| S
    H -->|"满足保持条件"| A["达标：提示音一次"]
    A --> S
    S -->|"曲目播完"| N["练习结束"]
```

- 每轮按曲目时间段去重，暂停与恢复保留已达标的段。
- 成功标记要先提交，再触发提示音；并发回调不得重复得分。
- 暂停、拖动播放进度、重新校准、断连、权限失效或数据过期时清除保持进度。拖动期间跳过方向判定，保留本轮已达标的段。
- 提示音走独立的非空间化混音路径，用户无需再寻找它；音频图详见文档 02。
- 播放提示音无需再录制或监听用户声音。

## 7. 生命周期与线程

| 情况 | MVP 行为 |
| --- | --- |
| 运动权限未决定 | 在用户开始训练时请求运动更新，允许系统展示授权 |
| 权限拒绝 / 受限 | 继续播放，提示运动权限入口，停止姿态判定 |
| 输出从耳机移到扬声器 | 暂停播放，清除未完成的校准与保持进度 |
| 姿态订阅断开、超时或出现错误 | 保留当前播放，清除旧姿态和保持进度，自动重试并重新校准 |
| 电话、音频中断 | 暂停；恢复时由用户继续并检查是否需重新校准 |
| App 进入后台 / 锁屏 | 首版暂停，不承诺后台训练 |
| 音频服务重置 | 重建 audio engine / player / environment，再检查路由与校准 |
| 前台切换主页、播放页、我的 | 保持同一训练会话，迷你播放条可直接暂停和继续 |
| 会话结束或销毁 | 停止运动与连接订阅，释放观察者和任务 |

建议用独立串行队列接收和处理姿态，UI 仅发布所需的降采样状态。SwiftUI 显示频率可以约 20–30 Hz，但这不是耳机硬件采样率承诺。`CMHeadphoneMotionManager` 当前公开表面没有类似 `CMMotionManager.deviceMotionUpdateInterval` 的耳机采样频率设置；也不能照搬后者的 reference-frame 启动重载。

采用 Swift 6 并发检查时明确隔离 Session 状态：传送值类型快照，避免把可变的 `CMDeviceMotion`/`CMAttitude` 实例跨线程长期共享。传感器处理、UI 更新与实时音频回调分开；不在实时音频线程分配对象或执行页面逻辑。

## 8. 最小可用版本验收

### P0：先证明核心技术闭环

1. 真机与目标 AirPods Pro 能持续收到实际姿态；拒绝授权、无耳机、断连均不产生伪成功。
2. 正式练习中保持头部朝前，检查声音与文字高亮是否随播放进度同步切换，再转头核对听到的相对方向。
3. 左、右、上、下四个固定声源逐一测试；左右符号、上下方向与实际动作一致。
4. 头部朝向误差达到最小时，用户主观也认为已朝向声音；记录不一致情况。
5. 静止保持、转动手机、耳机重戴后，验证音频与评分的参考系是否变化。
6. 原生自动与手动模式做对照，不同时施加同一份旋转。

### P1：再验产品稳定性

7. 每次停留期间，主轴方向连续匹配 200 ms 后最多响一次。跳过整个方位时轨迹仍继续。
8. 暂停、进入后台、音频中断、输出切换后不能继续累计保持时间。
9. 重新校准确实同时恢复听感与判定基准；若只能重置 UI 数值则不算通过。
10. 上下方向难以分辨时，应记录为感知问题并调整素材 / 个性化渲染实验，而不是放宽评分掩盖问题。

建议保存匿名本地调试记录：sample timestamp、目标 ID / 位置、映射后的 forward、方向误差、头追模式、状态切换。默认不保存个人身份、原始传感器长日志或上传数据。

## 9. 验证记录与下一步

核心播放页启动曲目后并行接收耳机姿态，完成校准后开始四向匹配。当前使用主线程串行处理 CoreMotion 回调，界面姿态发布上限为 25 Hz。样本顺序和间隔按 CoreMotion 时间戳计算，数据超时按本机收到回调的时间判定。暂停、恢复或姿态掉线时保留已跟上的时间段，恢复后重新校准。权限、耳机、输出路由和样本新鲜度共同决定能否计分。

`Tests/AlignmentChecks.swift` 使用合成姿态验证四向符号、非零参考姿态、主要动作方向、连续保持、每次停留仅触发一次、定时切换、迟滞和样本间断。可在 Mac 上执行：

```sh
swiftc NeckDisco/SessionPath.swift Tests/AlignmentChecks.swift -o /tmp/NeckDiscoAlignmentChecks && /tmp/NeckDiscoAlignmentChecks
```

本次已通过上述测试及 Xcode 的模拟器 Debug、未签名 iOS Release 构建。真机签名、耳机轴向、重新佩戴后的参考方向、音频和评分的一致性、上下听辨、延迟和功耗仍待实测。

## 10. 来源

下列为一手资料，访问日期均为 2026-12-02。正文的目标角、阈值、模块划分和验收要求为本项目工程建议。

- [M1：CMHeadphoneMotionManager](https://developer.apple.com/documentation/coremotion/cmheadphonemotionmanager)
- [M2：isListenerHeadTrackingEnabled（含 iOS 18 可用性）](https://developer.apple.com/documentation/avfaudio/avaudioenvironmentnode/islistenerheadtrackingenabled)
- [M3：Head Pose entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.coremotion.head-pose)
- [M4：authorizationStatus()](https://developer.apple.com/documentation/coremotion/cmheadphonemotionmanager/authorizationstatus())
- [M5：CMLogItem.timestamp](https://developer.apple.com/documentation/coremotion/cmlogitem/timestamp)
- [M6：listenerVectorOrientation](https://developer.apple.com/documentation/avfaudio/avaudioenvironmentnode/listenervectororientation)
- [M7：CMAttitude.multiply(byInverseOf:)](https://developer.apple.com/documentation/coremotion/cmattitude/multiply(byinverseof:))
- [M8：AVFAudio 更新，2024 年 6 月原生头追更新](https://developer.apple.com/documentation/updates/avfaudio)
- 本地证据：`iPhoneOS27.2.sdk/System/Library/Frameworks/CoreMotion.framework/Headers/` 中的 `CMHeadphoneMotionManager.h`、`CMHeadphoneMotionManagerDelegate.h`、`CMAttitude.h`；以及 `AVFAudio.framework/Headers/AVAudioEnvironmentNode.h`、`AVAudioTypes.h`。

配套阅读：[技术调研 02｜空间音频生成与实时渲染](02-空间音频生成与实时渲染.md)。
