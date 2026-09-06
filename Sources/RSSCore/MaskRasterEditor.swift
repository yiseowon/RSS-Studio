import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum MaskBrushMode: String, Codable, CaseIterable, Sendable { case add, erase }

public struct MaskRasterEditor: Sendable {
    public init() {}

    public func applying(points: [MaskPoint], radius: Double, mode: MaskBrushMode, to pngData: Data) throws -> Data {
        guard !points.isEmpty,
              let source = CGImageSourceCreateWithData(pngData as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return pngData }
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return pngData }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.setStrokeColor(gray: mode == .add ? 1 : 0, alpha: 1)
        context.setFillColor(gray: mode == .add ? 1 : 0, alpha: 1)
        let lineWidth = max(radius, 0.001) * Double(min(width, height)) * 2
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        let converted = points.map { CGPoint(x: $0.x * Double(width), y: (1 - $0.y) * Double(height)) }
        context.beginPath()
        context.move(to: converted[0])
        for point in converted.dropFirst() { context.addLine(to: point) }
        context.strokePath()
        if converted.count == 1 { context.fillEllipse(in: CGRect(x: converted[0].x - lineWidth / 2, y: converted[0].y - lineWidth / 2, width: lineWidth, height: lineWidth)) }
        guard let outputImage = context.makeImage() else { return pngData }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else { return pngData }
        CGImageDestinationAddImage(destination, outputImage, nil)
        guard CGImageDestinationFinalize(destination) else { return pngData }
        return output as Data
    }
}
