import Foundation
import simd

/// Run alongside SessionPath.swift with the macOS Swift compiler; no sensor or UI is simulated in the app.
@main
enum AlignmentChecks {
    static let neutral = simd_quatd(angle: 0, axis: [1, 0, 0])

    static func pose(pitch: Double = 0, yaw: Double = 0, roll: Double = 0,
                     reference: simd_quatd = neutral) -> HeadPose {
        let radians = Double.pi / 180
        let horizontal = simd_quatd(angle: -yaw * radians, axis: [0, 0, 1])
        let vertical = simd_quatd(angle: pitch * radians, axis: [1, 0, 0])
        let tilt = simd_quatd(angle: roll * radians, axis: [0, 1, 0])
        return HeadPose(reference: reference, current: reference * horizontal * vertical * tilt)
    }

    static func main() {
        let reference = simd_quatd(angle: 0.9, axis: simd_normalize([1, 1, 1]))
        let original = pose(pitch: 18, yaw: -32, roll: 7, reference: reference)
        precondition(abs(original.pitch - 18) < 0.001 && abs(original.yaw + 32) < 0.001)
        let untilted = pose(pitch: 18, yaw: -32, reference: reference)
        let expectedUp = simd_quatd(angle: 7 * .pi / 180, axis: original.forward).act(untilted.up)
        precondition(simd_distance(original.forward, untilted.forward) < 0.00001)
        precondition(simd_distance(original.up, expectedUp) < 0.00001)
        let calibrated = HeadPose(reference: reference, current: reference)
        precondition(simd_distance(calibrated.orientation.act([1, 0, 0]), SIMD3(1, 0, 0)) < 0.00001)

        for target in SessionPath.targets {
            let degrees = target.degrees.sign == .minus ? -10.0 : 10.0
            let vertical = target.direction == .up || target.direction == .down
            let aligned = pose(pitch: vertical ? degrees : 5, yaw: vertical ? 5 : degrees, roll: 12, reference: reference)
            var evaluator = AlignmentEvaluator()
            var events = 0
            for frame in 0...32 {
                if evaluator.evaluate(direction: target.direction, pose: aligned, time: Double(frame) / 16) {
                    precondition(frame == 4, "Must have at least 200 ms of continuous samples")
                    events += 1
                }
            }
            precondition(events == 1, "Expected exactly one confirmation per direction")
        }

        let aligned = pose(pitch: 10)
        for unmatched in [pose(), pose(pitch: 10, yaw: 30), pose(pitch: -10), pose(pitch: 10, yaw: 180)] {
            var evaluator = AlignmentEvaluator()
            precondition(!evaluator.evaluate(direction: .up, pose: aligned, time: 0))
            precondition(!evaluator.evaluate(direction: .up, pose: unmatched, time: 0.2))
            precondition(!evaluator.evaluate(direction: .up, pose: aligned, time: 0.25))
        }

        var largerMovement = AlignmentEvaluator()
        precondition(!largerMovement.evaluate(direction: .up, pose: pose(pitch: 45), time: 0))
        precondition(largerMovement.evaluate(direction: .up, pose: pose(pitch: 45), time: 0.2))

        var gap = AlignmentEvaluator()
        for time in [0.0, 0.1, 0.5, 0.4, 0.5, 0.6] {
            precondition(!gap.evaluate(direction: .up, pose: aligned, time: time))
        }
        precondition(gap.evaluate(direction: .up, pose: aligned, time: 0.71))

        let margin = pose(pitch: 7)
        var hysteresis = AlignmentEvaluator()
        precondition(!hysteresis.evaluate(direction: .up, pose: margin, time: 0))
        precondition(!hysteresis.evaluate(direction: .up, pose: margin, time: 0.2))
        precondition(!hysteresis.evaluate(direction: .up, pose: aligned, time: 0.3))
        precondition(hysteresis.evaluate(direction: .up, pose: margin, time: 0.51))

        let duration = 12.0
        let orderedTargets = [0, 3, 1, 2].map { SessionPath.targets[$0] }
        let stepDuration = duration / Double(orderedTargets.count)
        for (step, target) in orderedTargets.enumerated() {
            let start = Double(step) * stepDuration
            let next = orderedTargets[(step + 1) % orderedTargets.count]
            let dwell = SessionPath.source(at: start + 0.79 * stepDuration, duration: duration)
            precondition(dwell.step == step && dwell.isSettled && dwell.direction == target.direction)
            precondition(simd_distance(dwell.position, target.vector) < 0.00001)
            let leaving = SessionPath.source(at: start + 0.85 * stepDuration, duration: duration)
            let arriving = SessionPath.source(at: start + 0.95 * stepDuration, duration: duration)
            precondition(!leaving.isSettled && leaving.direction == target.direction)
            precondition(!arriving.isSettled && arriving.direction == next.direction)
            precondition(simd_distance(leaving.position, target.vector) > 0.001)
            precondition(abs(simd_length(arriving.position) - 1) < 0.00001)
        }
        let final = SessionPath.source(at: duration, duration: duration)
        precondition(final.step == 3 && final.direction == .up && !final.isSettled)
        precondition(simd_distance(final.position, SessionPath.targets[0].vector) < 0.00001)
        let songDuration = 214.360816
        let orbitDuration = songDuration / 9
        let markers = SessionPath.orbitMarkers(duration: songDuration)
        precondition(markers.count == 8 && markers.allSatisfy { $0 > 0 && $0 < 1 })
        precondition(SessionPath.orbitMarkers(duration: duration).isEmpty)
        for marker in markers {
            let source = SessionPath.source(at: marker * songDuration, duration: songDuration)
            precondition(simd_distance(source.position, SessionPath.targets[0].vector) < 0.00001)
        }
        for (step, targetIndex) in [0, 3, 1, 2, 0, 3].enumerated() {
            let source = SessionPath.source(at: (Double(step) + 0.5) * orbitDuration / 4, duration: songDuration)
            precondition(source.step == step && source.isSettled)
            precondition(simd_distance(source.position, SessionPath.targets[targetIndex].vector) < 0.00001)
        }
        let endOfSong = SessionPath.source(at: songDuration, duration: songDuration)
        precondition(endOfSong.step == 35)
        precondition(simd_distance(endOfSong.position, SessionPath.targets[0].vector) < 0.00001)
        // A missed direction leaves later arrivals and feedback on the same timeline.
        var matching = AlignmentEvaluator()
        var step = 0
        var scored = [Int]()
        for frame in 0..<192 {
            let time = Double(frame) / 16
            let sample = SessionPath.source(at: time, duration: duration)
            if sample.step != step {
                step = sample.step
                matching = AlignmentEvaluator()
            }
            guard sample.isSettled else { continue }
            let pitch = atan2(sample.position.y, hypot(sample.position.x, sample.position.z)) * 180 / .pi
            let yaw = atan2(sample.position.x, -sample.position.z) * 180 / .pi
            let current = step == 1 ? pose() : pose(pitch: pitch, yaw: yaw)
            if matching.evaluate(direction: sample.direction, pose: current, time: time) {
                scored.append(step)
            }
        }
        precondition(scored == [0, 2, 3])
        print("PASS: calibrated axes, broad direction matching, timed dwell and transitions, progress markers, missed steps, one-shot feedback, hold time, gaps and hysteresis")
    }
}
