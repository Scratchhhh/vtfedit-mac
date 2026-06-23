import Foundation

public enum VTFImageFormat: Int32, CaseIterable, Sendable {
    case none = -1
    case rgba8888 = 0
    case abgr8888 = 1
    case rgb888 = 2
    case bgr888 = 3
    case rgb565 = 4
    case i8 = 5
    case ia88 = 6
    case p8 = 7
    case a8 = 8
    case rgb888Bluescreen = 9
    case bgr888Bluescreen = 10
    case argb8888 = 11
    case bgra8888 = 12
    case dxt1 = 13
    case dxt3 = 14
    case dxt5 = 15
    case bgrx8888 = 16
    case bgr565 = 17
    case bgrx5551 = 18
    case bgra4444 = 19
    case dxt1OneBitAlpha = 20
    case bgra5551 = 21
    case uv88 = 22
    case uvwq8888 = 23
    case rgba16161616f = 24
    case rgba16161616 = 25
    case uvlx8888 = 26

    public var name: String {
        switch self {
        case .none: return "NONE"
        case .rgba8888: return "RGBA8888"
        case .abgr8888: return "ABGR8888"
        case .rgb888: return "RGB888"
        case .bgr888: return "BGR888"
        case .rgb565: return "RGB565"
        case .i8: return "I8"
        case .ia88: return "IA88"
        case .p8: return "P8"
        case .a8: return "A8"
        case .rgb888Bluescreen: return "RGB888 Bluescreen"
        case .bgr888Bluescreen: return "BGR888 Bluescreen"
        case .argb8888: return "ARGB8888"
        case .bgra8888: return "BGRA8888"
        case .dxt1: return "DXT1"
        case .dxt3: return "DXT3"
        case .dxt5: return "DXT5"
        case .bgrx8888: return "BGRX8888"
        case .bgr565: return "BGR565"
        case .bgrx5551: return "BGRX5551"
        case .bgra4444: return "BGRA4444"
        case .dxt1OneBitAlpha: return "DXT1 (1-bit alpha)"
        case .bgra5551: return "BGRA5551"
        case .uv88: return "UV88"
        case .uvwq8888: return "UVWQ8888"
        case .rgba16161616f: return "RGBA16161616F"
        case .rgba16161616: return "RGBA16161616"
        case .uvlx8888: return "UVLX8888"
        }
    }

    public var isCompressed: Bool {
        switch self {
        case .dxt1, .dxt1OneBitAlpha, .dxt3, .dxt5:
            return true
        default:
            return false
        }
    }

    public var bytesPerPixel: Int? {
        switch self {
        case .rgba8888, .abgr8888, .argb8888, .bgra8888, .bgrx8888,
             .uvwq8888, .uvlx8888:
            return 4
        case .rgb888, .bgr888, .rgb888Bluescreen, .bgr888Bluescreen:
            return 3
        case .rgb565, .bgr565, .ia88, .uv88,
             .bgrx5551, .bgra4444, .bgra5551:
            return 2
        case .i8, .a8, .p8:
            return 1
        case .rgba16161616f, .rgba16161616:
            return 8
        case .dxt1, .dxt1OneBitAlpha, .dxt3, .dxt5, .none:
            return nil
        }
    }

    public func imageSize(width: Int, height: Int) -> Int {
        switch self {
        case .none:
            return 0
        case .dxt1, .dxt1OneBitAlpha:
            let blocksX = max(1, (width + 3) / 4)
            let blocksY = max(1, (height + 3) / 4)
            return blocksX * blocksY * 8
        case .dxt3, .dxt5:
            let blocksX = max(1, (width + 3) / 4)
            let blocksY = max(1, (height + 3) / 4)
            return blocksX * blocksY * 16
        default:
            return width * height * (bytesPerPixel ?? 0)
        }
    }
}
