import CoreGraphics
import SwiftUI
import UIKit

struct AudioTheme {
    static func forTrack(_ track: DailyAudio) -> Self { byTrack[track] ?? neutral }

    // Warm the bundled palettes before the first navigation transition.
    static func prepare() { _ = byTrack }

    var pageBackground: some View { base.ignoresSafeArea() }

    private let base: Color
    let panel: Color

    private static let neutral = AudioTheme(source: UIColor(white: 0.35, alpha: 1))

    private static let byTrack: [DailyAudio: Self] = Dictionary(uniqueKeysWithValues: DailyAudio.allCases.map { track in
        let color = HomeArtwork.image(named: track.artwork).flatMap(coverColor)
        return (track, color.map(AudioTheme.init(source:)) ?? .neutral)
    })

    private init(source: UIColor) {
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        source.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: nil)

        base = Color(hue: hue, saturation: min(saturation, 0.70), brightness: min(max(brightness, 0.22), 0.26))
        panel = Color(hue: hue, saturation: min(saturation, 0.55), brightness: 0.30)
    }

    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private static func coverColor(_ image: UIImage) -> UIColor? {
        guard let cgImage = image.cgImage else { return nil }
        let side = min(cgImage.width, cgImage.height)
        let crop = CGRect(
            x: (cgImage.width - side) / 2,
            y: (cgImage.height - side) / 2,
            width: side,
            height: side
        )
        guard let square = cgImage.cropping(to: crop) else { return nil }

        let size = 48
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                      bytesPerRow: size * 4, space: colorSpace, bitmapInfo: bitmapInfo),
              let data = context.data else { return nil }
        // Sample the cover without blending adjacent pixels.
        context.interpolationQuality = .none
        context.draw(square, in: CGRect(x: 0, y: 0, width: size, height: size))

        let bytes = data.assumingMemoryBound(to: UInt8.self)
        let samples: [CoverSample] = stride(from: 0, to: size * size * 4, by: 4).compactMap { offset in
            guard bytes[offset + 3] == 255 else { return nil }
            return CoverSample(red: Int(bytes[offset]), green: Int(bytes[offset + 1]), blue: Int(bytes[offset + 2]))
        }
        let tinted = samples.filter(\.hasVisibleTint)
        let groups = Dictionary(grouping: tinted.isEmpty ? samples : tinted, by: \.bucket)
        let largest = groups.max { lhs, rhs in
            if lhs.value.count == rhs.value.count { return lhs.key < rhs.key }
            return lhs.value.count < rhs.value.count
        }?.value
        return largest?.min { $0.distanceToBucketCenter < $1.distanceToBucketCenter }?.color
    }

    private struct CoverSample {
        let red: Int
        let green: Int
        let blue: Int

        var hasVisibleTint: Bool {
            let peak = max(red, green, blue)
            return peak >= 36 && peak - min(red, green, blue) >= 12
        }

        // Quantize RGB to find the most common color range, then use a sampled pixel from it.
        var bucket: Int { (red / 32) * 64 + (green / 32) * 8 + blue / 32 }

        var distanceToBucketCenter: Int {
            abs(red % 32 - 16) + abs(green % 32 - 16) + abs(blue % 32 - 16)
        }

        var color: UIColor {
            UIColor(red: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
        }
    }
}
