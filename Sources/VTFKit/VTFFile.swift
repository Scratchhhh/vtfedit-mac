import Foundation

public struct VTFFile {

    public let majorVersion: Int
    public let minorVersion: Int
    public let width: Int
    public let height: Int
    public let depth: Int
    public let frameCount: Int
    public let firstFrame: Int
    public let faceCount: Int
    public let mipmapCount: Int
    public let format: VTFImageFormat
    public let flags: UInt32

    public var versionString: String { "\(majorVersion).\(minorVersion)" }
    public var isCubemap: Bool { (flags & Self.flagEnvmap) != 0 }

    private let highResDataOffset: Int
    private let bytes: [UInt8]

    private static let flagEnvmap: UInt32 = 0x4000

    public init(data: Data) throws {
        let bytes = [UInt8](data)
        self.bytes = bytes

        guard bytes.count >= 64 else {
            throw VTFError.truncated("header is shorter than 64 bytes")
        }
        guard bytes[0] == 0x56, bytes[1] == 0x54, bytes[2] == 0x46, bytes[3] == 0x00 else {
            throw VTFError.notVTF
        }

        func u16(_ o: Int) -> Int {
            Int(UInt16(bytes[o]) | (UInt16(bytes[o + 1]) << 8))
        }
        func u32(_ o: Int) -> UInt32 {
            UInt32(bytes[o]) | (UInt32(bytes[o + 1]) << 8)
                | (UInt32(bytes[o + 2]) << 16) | (UInt32(bytes[o + 3]) << 24)
        }

        let major = Int(u32(4))
        let minor = Int(u32(8))
        let headerSize = Int(u32(12))
        let width = u16(16)
        let height = u16(18)
        let flags = u32(20)
        let frames = max(1, u16(24))
        let firstFrame = u16(26)
        let highResFormatRaw = Int32(bitPattern: u32(52))
        let mipmapCount = max(1, Int(bytes[56]))
        let lowResFormatRaw = Int32(bitPattern: u32(57))
        let lowResWidth = Int(bytes[61])
        let lowResHeight = Int(bytes[62])

        guard let format = VTFImageFormat(rawValue: highResFormatRaw) else {
            throw VTFError.unsupportedFormat("unknown high-res format id \(highResFormatRaw)")
        }

        var depth = 1
        if (major > 7) || (major == 7 && minor >= 2) {
            if bytes.count >= 65 {
                depth = max(1, u16(63))
            }
        }

        self.majorVersion = major
        self.minorVersion = minor
        self.width = width
        self.height = height
        self.depth = depth
        self.frameCount = frames
        self.firstFrame = firstFrame
        self.faceCount = (flags & Self.flagEnvmap) != 0 ? 6 : 1
        self.mipmapCount = mipmapCount
        self.format = format
        self.flags = flags

        if (major > 7) || (major == 7 && minor >= 3) {
            guard bytes.count >= 80 else {
                throw VTFError.truncated("7.3+ header missing resource directory")
            }
            let numResources = Int(u32(68))
            var highResOffset: Int?
            for i in 0..<numResources {
                let entry = 80 + i * 8
                guard entry + 8 <= bytes.count else {
                    throw VTFError.truncated("resource entry \(i) out of range")
                }
                let tag0 = bytes[entry]
                let tag1 = bytes[entry + 1]
                let tag2 = bytes[entry + 2]
                let resFlags = bytes[entry + 3]
                let offset = Int(u32(entry + 4))
                if tag0 == 0x30, tag1 == 0x00, tag2 == 0x00, (resFlags & 0x02) == 0 {
                    highResOffset = offset
                }
            }
            guard let off = highResOffset else {
                throw VTFError.decodeFailed("no high-res image resource found")
            }
            self.highResDataOffset = off
        } else {
            var lowResSize = 0
            if let lowResFormat = VTFImageFormat(rawValue: lowResFormatRaw),
               lowResFormat != .none, lowResWidth > 0, lowResHeight > 0 {
                lowResSize = lowResFormat.imageSize(width: lowResWidth, height: lowResHeight)
            }
            self.highResDataOffset = headerSize + lowResSize
        }
    }

    public func decode(frame: Int = 0, face: Int = 0) throws -> RGBAImage {
        guard width > 0, height > 0 else {
            throw VTFError.decodeFailed("zero-sized image")
        }
        let targetFrame = min(max(frame, 0), frameCount - 1)
        let targetFace = min(max(face, 0), faceCount - 1)
        let offset = mip0Offset(frame: targetFrame, face: targetFace)
        let raw = try decodeImage(at: offset, width: width, height: height)
        return RGBAImage(width: width, height: height, pixels: raw)
    }

    private func mip0Offset(frame: Int, face: Int) -> Int {
        var skip = 0
        if mipmapCount > 1 {
            for m in stride(from: mipmapCount - 1, through: 1, by: -1) {
                let mw = max(1, width >> m)
                let mh = max(1, height >> m)
                let ms = max(1, depth >> m)
                skip += format.imageSize(width: mw, height: mh) * frameCount * faceCount * ms
            }
        }
        let mip0Size = format.imageSize(width: width, height: height)
        let slices = max(1, depth)
        let imageIndex = (frame * faceCount + face) * slices
        return highResDataOffset + skip + imageIndex * mip0Size
    }

    private func decodeImage(at offset: Int, width: Int, height: Int) throws -> [UInt8] {
        switch format {
        case .dxt1, .dxt1OneBitAlpha:
            return try BlockDecompress.decodeDXT1(bytes, offset: offset, width: width, height: height)
        case .dxt3:
            return try BlockDecompress.decodeDXT3(bytes, offset: offset, width: width, height: height)
        case .dxt5:
            return try BlockDecompress.decodeDXT5(bytes, offset: offset, width: width, height: height)
        default:
            return try decodeUncompressed(at: offset, width: width, height: height)
        }
    }

    private func decodeUncompressed(at offset: Int, width: Int, height: Int) throws -> [UInt8] {
        guard let bpp = format.bytesPerPixel else {
            throw VTFError.unsupportedFormat(format.name)
        }
        let pixelCount = width * height
        let needed = offset + pixelCount * bpp
        guard bytes.count >= needed else {
            throw VTFError.truncated("\(format.name) image needs \(needed) bytes, have \(bytes.count)")
        }

        var dst = [UInt8](repeating: 0, count: pixelCount * 4)

        for i in 0..<pixelCount {
            let s = offset + i * bpp
            let d = i * 4
            var r: UInt8 = 0, g: UInt8 = 0, b: UInt8 = 0, a: UInt8 = 255

            switch format {
            case .rgba8888:
                r = bytes[s]; g = bytes[s + 1]; b = bytes[s + 2]; a = bytes[s + 3]
            case .abgr8888:
                a = bytes[s]; b = bytes[s + 1]; g = bytes[s + 2]; r = bytes[s + 3]
            case .argb8888:
                a = bytes[s]; r = bytes[s + 1]; g = bytes[s + 2]; b = bytes[s + 3]
            case .bgra8888:
                b = bytes[s]; g = bytes[s + 1]; r = bytes[s + 2]; a = bytes[s + 3]
            case .bgrx8888:
                b = bytes[s]; g = bytes[s + 1]; r = bytes[s + 2]; a = 255
            case .uvwq8888, .uvlx8888:
                r = bytes[s]; g = bytes[s + 1]; b = bytes[s + 2]; a = 255
            case .rgb888, .rgb888Bluescreen:
                r = bytes[s]; g = bytes[s + 1]; b = bytes[s + 2]; a = 255
            case .bgr888, .bgr888Bluescreen:
                b = bytes[s]; g = bytes[s + 1]; r = bytes[s + 2]; a = 255
            case .rgb565:
                let c = UInt16(bytes[s]) | (UInt16(bytes[s + 1]) << 8)
                (r, g, b) = Self.expand565(c)
            case .bgr565:
                let c = UInt16(bytes[s]) | (UInt16(bytes[s + 1]) << 8)
                let (rr, gg, bb) = Self.expand565(c)
                r = bb; g = gg; b = rr
            case .i8:
                let v = bytes[s]; r = v; g = v; b = v; a = 255
            case .ia88:
                let v = bytes[s]; r = v; g = v; b = v; a = bytes[s + 1]
            case .a8:
                r = 0; g = 0; b = 0; a = bytes[s]
            case .p8:
                let v = bytes[s]; r = v; g = v; b = v; a = 255
            case .uv88:
                r = bytes[s]; g = bytes[s + 1]; b = 0; a = 255
            case .bgra4444:
                let c = UInt16(bytes[s]) | (UInt16(bytes[s + 1]) << 8)
                let b4 = UInt8(c & 0xF), g4 = UInt8((c >> 4) & 0xF)
                let r4 = UInt8((c >> 8) & 0xF), a4 = UInt8((c >> 12) & 0xF)
                r = r4 * 17; g = g4 * 17; b = b4 * 17; a = a4 * 17
            case .bgra5551, .bgrx5551:
                let c = UInt16(bytes[s]) | (UInt16(bytes[s + 1]) << 8)
                let b5 = Int(c & 0x1F)
                let g5 = Int((c >> 5) & 0x1F)
                let r5 = Int((c >> 10) & 0x1F)
                let a1 = Int((c >> 15) & 0x1)
                r = UInt8((r5 << 3) | (r5 >> 2))
                g = UInt8((g5 << 3) | (g5 >> 2))
                b = UInt8((b5 << 3) | (b5 >> 2))
                a = (format == .bgra5551) ? (a1 == 1 ? 255 : 0) : 255
            case .rgba16161616:
                r = bytes[s + 1]; g = bytes[s + 3]; b = bytes[s + 5]; a = bytes[s + 7]
            case .rgba16161616f:
                r = Self.half8(bytes, s)
                g = Self.half8(bytes, s + 2)
                b = Self.half8(bytes, s + 4)
                a = Self.half8(bytes, s + 6)
            default:
                throw VTFError.unsupportedFormat(format.name)
            }

            dst[d] = r; dst[d + 1] = g; dst[d + 2] = b; dst[d + 3] = a
        }
        return dst
    }

    private static func expand565(_ c: UInt16) -> (UInt8, UInt8, UInt8) {
        let r5 = Int((c >> 11) & 0x1F)
        let g6 = Int((c >> 5) & 0x3F)
        let b5 = Int(c & 0x1F)
        return (UInt8((r5 << 3) | (r5 >> 2)),
                UInt8((g6 << 2) | (g6 >> 4)),
                UInt8((b5 << 3) | (b5 >> 2)))
    }

    private static func half8(_ bytes: [UInt8], _ offset: Int) -> UInt8 {
        let bits = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
        let value = halfToFloat(bits)
        let clamped = min(max(value, 0), 1)
        return UInt8((clamped * 255).rounded())
    }

    private static func halfToFloat(_ h: UInt16) -> Float {
        let sign = Int32((h >> 15) & 0x1)
        let exponent = Int32((h >> 10) & 0x1F)
        let mantissa = Int32(h & 0x3FF)

        var f: Float
        if exponent == 0 {
            f = Float(mantissa) * powf(2, -24)
        } else if exponent == 31 {
            f = mantissa == 0 ? .infinity : .nan
        } else {
            f = Float(mantissa + 1024) * powf(2, Float(exponent) - 25)
        }
        return sign == 1 ? -f : f
    }
}
