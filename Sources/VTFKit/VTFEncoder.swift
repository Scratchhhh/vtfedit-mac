import Foundation

public struct VTFEncodeOptions: Sendable {
    public var format: VTFImageFormat
    public var generateMipmaps: Bool

    public init(format: VTFImageFormat = .dxt5, generateMipmaps: Bool = true) {
        self.format = format
        self.generateMipmaps = generateMipmaps
    }
}

public enum VTFEncoder {

    public static let supportedFormats: [VTFImageFormat] = [.dxt1, .dxt5, .bgra8888, .rgba8888]

    public static func encode(_ image: RGBAImage, options: VTFEncodeOptions) throws -> Data {
        guard image.width > 0, image.height > 0 else {
            throw VTFError.decodeFailed("cannot encode an empty image")
        }
        let format = options.format

        var levels: [RGBAImage] = [image]
        if options.generateMipmaps {
            var current = image
            while current.width > 1 || current.height > 1 {
                current = current.halved()
                levels.append(current)
            }
        }
        let mipCount = levels.count

        var thumb = image
        while thumb.width > 16 || thumb.height > 16 { thumb = thumb.halved() }
        let thumbBytes = BlockCompress.encodeDXT1(thumb.pixels, width: thumb.width, height: thumb.height)

        var data = [UInt8](repeating: 0, count: 80)
        data[0] = 0x56; data[1] = 0x54; data[2] = 0x46; data[3] = 0x00
        putU32(&data, 4, 7)
        putU32(&data, 8, 2)
        putU32(&data, 12, 80)
        putU16(&data, 16, UInt16(image.width))
        putU16(&data, 18, UInt16(image.height))
        putU32(&data, 20, flags(for: format))
        putU16(&data, 24, 1)
        putU16(&data, 26, 0)
        putF32(&data, 48, 1.0)
        putU32(&data, 52, UInt32(bitPattern: format.rawValue))
        data[56] = UInt8(min(mipCount, 255))
        putU32(&data, 57, UInt32(bitPattern: VTFImageFormat.dxt1.rawValue))
        data[61] = UInt8(thumb.width)
        data[62] = UInt8(thumb.height)
        putU16(&data, 63, 1)

        data.append(contentsOf: thumbBytes)
        for m in stride(from: mipCount - 1, through: 0, by: -1) {
            data.append(contentsOf: encodeLevel(levels[m], format: format))
        }
        return Data(data)
    }

    private static func encodeLevel(_ image: RGBAImage, format: VTFImageFormat) -> [UInt8] {
        switch format {
        case .dxt1, .dxt1OneBitAlpha:
            return BlockCompress.encodeDXT1(image.pixels, width: image.width, height: image.height)
        case .dxt5:
            return BlockCompress.encodeDXT5(image.pixels, width: image.width, height: image.height)
        case .rgba8888:
            return image.pixels
        default:
            return packBGRA(image)
        }
    }

    private static func packBGRA(_ image: RGBAImage) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: image.pixels.count)
        let count = image.width * image.height
        for i in 0..<count {
            let s = i * 4
            out[s] = image.pixels[s + 2]
            out[s + 1] = image.pixels[s + 1]
            out[s + 2] = image.pixels[s]
            out[s + 3] = image.pixels[s + 3]
        }
        return out
    }

    private static func flags(for format: VTFImageFormat) -> UInt32 {
        switch format {
        case .dxt5, .bgra8888, .rgba8888:
            return 0x2000
        default:
            return 0
        }
    }

    private static func putU16(_ data: inout [UInt8], _ offset: Int, _ value: UInt16) {
        data[offset] = UInt8(value & 0xFF)
        data[offset + 1] = UInt8((value >> 8) & 0xFF)
    }

    private static func putU32(_ data: inout [UInt8], _ offset: Int, _ value: UInt32) {
        data[offset] = UInt8(value & 0xFF)
        data[offset + 1] = UInt8((value >> 8) & 0xFF)
        data[offset + 2] = UInt8((value >> 16) & 0xFF)
        data[offset + 3] = UInt8((value >> 24) & 0xFF)
    }

    private static func putF32(_ data: inout [UInt8], _ offset: Int, _ value: Float) {
        putU32(&data, offset, value.bitPattern)
    }
}
