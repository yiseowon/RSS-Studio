import CoreImage
import CoreML
import Foundation

public enum DepthProcessingError: LocalizedError {
    case unreadableImage
    case missingDepthOutput
    case cannotEncodeDepth

    public var errorDescription: String? {
        switch self {
        case .unreadableImage: "Could not decode the source image."
        case .missingDepthOutput: "Depth Anything did not return a depth map."
        case .cannotEncodeDepth: "Could not encode the depth map."
        }
    }
}

public struct DepthAnythingCoreMLProcessor: DepthProcessor {
    public let id = "local.depth-anything-v2-coreml"
    public let displayName = "Depth Anything V2 Core ML"
    public var modelURL: URL

    public init(modelURL: URL) { self.modelURL = modelURL }

    public func processDepth(_ request: DepthProcessRequest) async throws -> DepthProcessResult {
        try await cancellableWorker {
            try ProcessExecution.acquireModelSlot()
            defer { ProcessExecution.releaseModelSlot() }
            try Task.checkCancellation()
            guard let image = CIImage(data: request.sourceData),
                  let cgImage = CIContext().createCGImage(image, from: image.extent) else {
                throw DepthProcessingError.unreadableImage
            }
            let compiled = try MLModel.compileModel(at: modelURL)
            defer { try? FileManager.default.removeItem(at: compiled) }
            let configuration = MLModelConfiguration()
            configuration.computeUnits = .all
            let model = try MLModel(contentsOf: compiled, configuration: configuration)
            let input = try MLFeatureValue(
                cgImage: cgImage,
                pixelsWide: 518,
                pixelsHigh: 392,
                pixelFormatType: kCVPixelFormatType_32ARGB,
                options: nil
            )
            let features = try MLDictionaryFeatureProvider(dictionary: ["image": input])
            let prediction = try model.prediction(from: features)
            try Task.checkCancellation()
            guard let buffer = prediction.featureValue(for: "depth")?.imageBufferValue else {
                throw DepthProcessingError.missingDepthOutput
            }
            let depth = CIImage(cvPixelBuffer: buffer)
            let colorSpace = CGColorSpaceCreateDeviceGray()
            guard let data = CIContext().pngRepresentation(of: depth, format: .L16, colorSpace: colorSpace) else {
                throw DepthProcessingError.cannotEncodeDepth
            }
            try FileManager.default.createDirectory(at: request.outputDirectory, withIntermediateDirectories: true)
            try data.write(to: request.outputDirectory.appending(path: "depth.png"), options: .atomic)
            return DepthProcessResult(processorID: id, depthMapData: data)
        }
    }
}
