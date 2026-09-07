import CoreGraphics
import Foundation
import ImageIO

public enum StyleAnalysisError: LocalizedError {
    case noReadableReferences

    public var errorDescription: String? { "Add at least one readable style reference." }
}

public struct StyleAnalyzer: Sendable {
    public init() {}

    public func analyze(_ images: [Data], name: String = "Project Look") throws -> StyleProfile {
        var colors: [UInt16: Int] = [:]
        var saturation = 0.0
        var brightness = 0.0
        var edgeCount = 0
        var sampleCount = 0

        for data in images {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  let pixels = pixels(from: image) else { continue }
            for y in 0..<64 {
                for x in 0..<64 {
                    let offset = (y * 64 + x) * 4
                    let r = Double(pixels[offset]) / 255
                    let g = Double(pixels[offset + 1]) / 255
                    let b = Double(pixels[offset + 2]) / 255
                    let maximum = max(r, g, b)
                    let minimum = min(r, g, b)
                    saturation += maximum == 0 ? 0 : (maximum - minimum) / maximum
                    brightness += maximum
                    let key = UInt16(pixels[offset] >> 4) << 8 | UInt16(pixels[offset + 1] >> 4) << 4 | UInt16(pixels[offset + 2] >> 4)
                    colors[key, default: 0] += 1
                    if x > 0 {
                        let previous = offset - 4
                        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
                        let previousLuminance = (0.2126 * Double(pixels[previous]) + 0.7152 * Double(pixels[previous + 1]) + 0.0722 * Double(pixels[previous + 2])) / 255
                        if abs(luminance - previousLuminance) > 0.18 { edgeCount += 1 }
                    }
                    sampleCount += 1
                }
            }
        }
        guard sampleCount > 0 else { throw StyleAnalysisError.noReadableReferences }
        let averageSaturation = saturation / Double(sampleCount)
        let averageBrightness = brightness / Double(sampleCount)
        let edgeDensity = Double(edgeCount) / Double(sampleCount)
        let palette = colors.sorted { $0.value > $1.value }.prefix(8).map { key, _ in
            let r = Int((key >> 8) & 0xF) * 17
            let g = Int((key >> 4) & 0xF) * 17
            let b = Int(key & 0xF) * 17
            return String(format: "#%02X%02X%02X", r, g, b)
        }
        var descriptors = ["clean 2D production drawing"]
        descriptors.append(edgeDensity > 0.16 ? "crisp dense line work" : edgeDensity > 0.09 ? "controlled medium line density" : "restrained soft line density")
        descriptors.append(averageSaturation > 0.48 ? "vivid controlled colors" : averageSaturation > 0.28 ? "moderately restrained colors" : "muted restrained colors")
        descriptors.append(averageBrightness > 0.72 ? "bright value range" : averageBrightness < 0.42 ? "low-key value range" : "balanced value range")
        return StyleProfile(name: name, referenceCount: images.count, palette: palette, averageSaturation: averageSaturation, averageBrightness: averageBrightness, edgeDensity: edgeDensity, descriptors: descriptors)
    }

    private func pixels(from image: CGImage) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: 64 * 64 * 4)
        guard let context = CGContext(data: &pixels, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 64, height: 64))
        return pixels
    }
}
