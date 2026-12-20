import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImageCompression {
    static func candidates(_ source: URL, in folder: URL, preset: QualityPreset, allowConversion: Bool) throws -> [URL] {
        guard let input = CGImageSourceCreateWithURL(source as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else {
            throw ActionError.failed(String(localized: "Image unreadable"))
        }
        if let depth = properties[kCGImagePropertyDepth] as? Int, depth < 8 { return [] }
        // Flattening animation is not compression. Preserve the original instead.
        guard CGImageSourceGetCount(input) == 1 else { return [] }
        let type = CGImageSourceGetType(input) as String? ?? ""
        let format: ImageFormat = type == UTType.jpeg.identifier ? .jpeg : (type == UTType.heic.identifier || type == UTType.heif.identifier ? .heic : .png)
        let bounded = Int64(width) * Int64(height) > Limits.imageBitmapMaxPixels || ExecutionContext.report?.lowMemory == true
        guard let decoded = CGImageSourceCreateThumbnailAtIndex(input, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(max(width, height), format == .png && !bounded ? max(width, height) : min(preset.maxDimension, Limits.imageWorkDimension))
        ] as CFDictionary) else { throw ActionError.failed(String(localized: "Image unreadable")) }
        // Explicit sRGB, 8-bit or less; ImageIO applies orientation before this step.
        guard Int64(decoded.width) * Int64(decoded.height) <= Limits.imageBitmapMaxPixels else {
            throw ActionError.failed(String(localized: "Image too large"))
        }
        guard let context = CGContext(data: nil, width: decoded.width, height: decoded.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw ActionError.failed(String(localized: "Image too large"))
        }
        let bounds = CGRect(x: 0, y: 0, width: decoded.width, height: decoded.height)
        if Int64(width) * Int64(height) > Limits.imageTileThreshold {
            // ImageIO first streams/downsamples the source; colour conversion
            // then touches bounded row tiles, never a source-sized RGB bitmap.
            for y in stride(from: 0, to: decoded.height, by: Limits.imageTileRows) {
                try Task.checkCancellation()
                autoreleasepool {
                    context.saveGState()
                    context.clip(to: CGRect(x: 0, y: y, width: decoded.width, height: min(Limits.imageTileRows, decoded.height - y)))
                    context.draw(decoded, in: bounds); context.restoreGState()
                }
            }
        } else { context.draw(decoded, in: bounds) }
        guard let image = context.makeImage() else { return [] }
        let raw = context.data!.assumingMemoryBound(to: UInt8.self)
        let transparent = (0..<decoded.height).contains { y in
            (0..<decoded.width).contains { x in raw[y * context.bytesPerRow + x * 4 + 3] < 255 }
        }
        var outputs: [URL] = []
        func encode(_ pixels: CGImage, _ format: ImageFormat, _ stage: String) throws {
            try Task.checkCancellation()
            let url = folder.appendingPathComponent(stage + "." + format.fileExtension)
            guard let output = CGImageDestinationCreateWithURL(url as CFURL, format.contentType.identifier as CFString, 1, nil) else { return }
            let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: preset.quality,
                kCGImageDestinationEmbedThumbnail: false, kCGImageMetadataShouldExcludeGPS: true, kCGImageMetadataShouldExcludeXMP: true]
            CGImageDestinationAddImage(output, pixels, options as CFDictionary)
            guard CGImageDestinationFinalize(output), valid(url) else { try? FileManager.default.removeItem(at: url); return }
            if format == .png { try PNGMetadataStripper.strip(at: url) }
            CompressionPolicy.record(stage, bytes: try CompressionPolicy.bytes(url)); outputs.append(url)
        }
        try encode(format == .png && decoded.bitsPerComponent < 8 ? decoded : image, format, "reencode")
        if format == .png {
            // Preserve transparency and low-bit-depth inputs. Quantization is lossy
            // and limited to Tiny/Balanced; Best always retains all pixel colours.
            if preset != .best && !transparent && decoded.bitsPerComponent >= 8, let quantized = indexed(image) {
                try encode(quantized, .png, "palette")
            }
            if allowConversion && !transparent {
                try encode(image, .jpeg, "jpeg")
                if ImageFormat.supported.contains(.webp) { try encode(image, .webp, "webp") }
            }
        }
        return outputs
    }
    static func valid(_ url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetStatus(source) == .statusComplete,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return false }
        return image.width > 0 && image.height > 0
    }
    private static func indexed(_ image: CGImage) -> CGImage? {
        guard let c = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let memory = c.data else { return nil }
        c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let pixels = memory.assumingMemoryBound(to: UInt8.self)
        let count = image.width * image.height
        var indices = Data(count: count)
        indices.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
            for i in 0..<count { out[i] = (pixels[i*4] & 0xe0) | ((pixels[i*4+1] >> 3) & 0x1c) | (pixels[i*4+2] >> 6) }
        }
        var palette = [UInt8]()
        for i in 0..<256 { palette += [UInt8((i >> 5) * 255 / 7), UInt8(((i >> 2) & 7) * 255 / 7), UInt8((i & 3) * 255 / 3)] }
        return palette.withUnsafeBufferPointer { table in
            guard let space = CGColorSpace(indexedBaseSpace: CGColorSpace(name: CGColorSpace.sRGB)!, last: 255, colorTable: table.baseAddress!),
                  let provider = CGDataProvider(data: indices as CFData) else { return nil }
            return CGImage(width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: image.width,
                space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        }
    }
}
