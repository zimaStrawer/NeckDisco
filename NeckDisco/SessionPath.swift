import Foundation
import simd

enum Direction: String, CaseIterable {
    case up = "上", down = "下", left = "左", right = "右"

    var instruction: String {
        switch self {
        case .up: "慢慢抬头"
        case .down: "慢慢低头"
        case .left: "慢慢向左转头"
        case .right: "慢慢向右转头"
        }
    }

    var guidance: String {
        switch self {
        case .up: "下巴轻抬，肩膀保持放松。"
        case .down: "下巴轻收，肩膀保持放松。"
        case .left, .right: "肩膀朝前，轻轻转头即可。"
        }
    }

    func components(of pose: HeadPose) -> (primary: Double, secondary: Double) {
        switch self {
        case .up: (pose.pitch, pose.yaw)
        case .down: (-pose.pitch, pose.yaw)
        case .left: (-pose.yaw, pose.pitch)
        case .right: (pose.yaw, pose.pitch)
        }
    }
}

struct Target {
    let direction: Direction
    /// Signed pitch (vertical targets) or yaw (horizontal targets), in degrees.
    let degrees: Double

    var vector: SIMD3<Double> {
        let angle = degrees * .pi / 180
        switch direction {
        case .up, .down: return [0, sin(angle), -cos(angle)]
        case .left, .right: return [sin(angle), 0, -cos(angle)]
        }
    }
}

enum SessionPath {
    struct Sample {
        let position: SIMD3<Double>
        let direction: Direction
        let step: Int
        let isSettled: Bool
    }

    static let targets = [Target(direction: .up, degrees: 25), Target(direction: .down, degrees: -20),
                          Target(direction: .left, degrees: -25), Target(direction: .right, degrees: 25)]
    private static let orbitTargets = [targets[0], targets[3], targets[1], targets[2]]
    private static let orbitDuration: TimeInterval = 24
    private static let dwellFraction = 0.8

    static func orbitMarkers(duration: TimeInterval) -> [Double] {
        let count = orbitCount(duration: duration)
        return (1..<count).map { Double($0) / Double(count) }
    }

    static func source(at time: TimeInterval, duration: TimeInterval) -> Sample {
        let progress = duration > 0 ? min(1, max(0, time / duration)) : 0
        let stepCount = orbitCount(duration: duration) * orbitTargets.count
        let pathPosition = progress * Double(stepCount)
        let step = min(Int(pathPosition), stepCount - 1)
        let fraction = pathPosition - Double(step)
        let index = step % orbitTargets.count
        let current = orbitTargets[index]
        if fraction < dwellFraction {
            return Sample(position: current.vector, direction: current.direction, step: step, isSettled: true)
        }

        let next = orbitTargets[(index + 1) % orbitTargets.count]
        let transition = (fraction - dwellFraction) / (1 - dwellFraction)
        let blend = transition * transition * (3 - 2 * transition)
        let position = simd_normalize(current.vector * (1 - blend) + next.vector * blend)
        let direction = blend < 0.5 ? current.direction : next.direction
        return Sample(position: position, direction: direction, step: step, isSettled: false)
    }

    private static func orbitCount(duration: TimeInterval) -> Int {
        guard duration.isFinite, duration > 0 else { return 1 }
        return max(1, Int((duration / orbitDuration).rounded()))
    }
}

struct HeadPose {
    let orientation: simd_quatd
    var forward: SIMD3<Double> { orientation.act([0, 0, -1]) }
    var up: SIMD3<Double> { orientation.act([0, 1, 0]) }
    var pitch: Double { atan2(forward.y, hypot(forward.x, forward.z)) * 180 / .pi }
    var yaw: Double { atan2(forward.x, -forward.z) * 180 / .pi }

    init(reference: simd_quatd, current: simd_quatd) {
        // The quaternion's imaginary part transforms in the same way as its rotation axis.
        // Map headphone (+right,+front,+up) into the shared scene (+right,+up,-front).
        let relative = simd_normalize(reference.inverse * current)
        let axis = relative.imag
        orientation = simd_quatd(ix: axis.x, iy: axis.z, iz: -axis.y, r: relative.real)
    }
}

struct AlignmentEvaluator {
    static let enterAngle = 8.0
    static let exitAngle = 6.0
    static let holdTime = 0.2
    static let maximumGap = 0.25
    static let feedbackTime = 1.2

    private var lastTime: TimeInterval?
    private var entered: TimeInterval?
    private(set) var didSucceed = false

    mutating func evaluate(direction: Direction, pose: HeadPose, time: TimeInterval) -> Bool {
        guard !didSucceed, time.isFinite else { return false }
        if let lastTime {
            guard time > lastTime else { return false }
            if time - lastTime > Self.maximumGap { entered = nil }
        }
        lastTime = time
        let (primary, secondary) = direction.components(of: pose)
        let minimumAngle = entered == nil ? Self.enterAngle : Self.exitAngle
        let dominance = entered == nil ? 1.0 : 0.8
        guard pose.forward.z < 0, primary >= minimumAngle, primary >= abs(secondary) * dominance else {
            entered = nil
            return false
        }
        if entered == nil { entered = time }
        guard let entered, time - entered >= Self.holdTime else { return false }
        didSucceed = true
        return true
    }
}
