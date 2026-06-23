import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum ImageExportFormat: String, CaseIterable, Sendable {
    case png
    case tga
    case tiff
    case jpeg

    public var fileExtension: String { rawValue }

    public var displayName: String {
        switch self {
        case .png: return "PNG"
        case .tga: return "TGA"
        case .tiff: return "TIFF"
        case .jpeg: return "JPEG"
        }
    }
}

public struct RGBAImage: Sendable {
    public let width: Int
    public let height: Int
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(pixels.count == width * height * 4,
                     "pixel buffer size does not match dimensions")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    public func makeCGImage() -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    public func write(to url: URL, as format: ImageExportFormat) throws {
        switch format {
        case .tga:
            try Data(encodeTGA()).write(to: url)
        case .png:
            try writeViaImageIO(to: url, type: UTType.png, options: nil)
        case .tiff:
            try writeViaImageIO(to: url, type: UTType.tiff, options: nil)
        case .jpeg:
            let opts: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.92]
            try writeViaImageIO(to: url, type: UTType.jpeg, options: opts as CFDictionary)
        }
    }

    public func writePNG(to url: URL) throws {
        try write(to: url, as: .png)
    }

    private func writeViaImageIO(to url: URL, type: UTType, options: CFDictionary?) throws {
        guard let cgImage = makeCGImage() else {
            throw VTFError.decodeFailed("could not create CGImage for export")
        }
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, type.identifier as CFString, 1, nil
        ) else {
            throw VTFError.decodeFailed("could not create image destination at \(url.path)")
        }
        CGImageDestinationAddImage(destination, cgImage, options)
        guard CGImageDestinationFinalize(destination) else {
            throw VTFError.decodeFailed("could not write image to \(url.path)")
        }
    }

    private func encodeTGA() -> [UInt8] {
        var out = [UInt8]()
        out.reserveCapacity(18 + width * height * 4)
        out.append(contentsOf: [0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        out.append(UInt8(width & 0xFF)); out.append(UInt8((width >> 8) & 0xFF))
        out.append(UInt8(height & 0xFF)); out.append(UInt8((height >> 8) & 0xFF))
        out.append(32)
        out.append(0x28)
        for i in 0..<(width * height) {
            let s = i * 4
            out.append(pixels[s + 2])
            out.append(pixels[s + 1])
            out.append(pixels[s])
            out.append(pixels[s + 3])
        }
        return out
    }

    public func halved() -> RGBAImage {
        let nw = max(1, width / 2)
        let nh = max(1, height / 2)
        var out = [UInt8](repeating: 0, count: nw * nh * 4)
        for y in 0..<nh {
            for x in 0..<nw {
                let sx = x * 2
                let sy = y * 2
                for c in 0..<4 {
                    var sum = 0
                    for dy in 0..<2 {
                        for dx in 0..<2 {
                            let xx = min(sx + dx, width - 1)
                            let yy = min(sy + dy, height - 1)
                            sum += Int(pixels[(yy * width + xx) * 4 + c])
                        }
                    }
                    out[(y * nw + x) * 4 + c] = UInt8(sum / 4)
                }
            }
        }
        return RGBAImage(width: nw, height: nh, pixels: out)
    }
}
