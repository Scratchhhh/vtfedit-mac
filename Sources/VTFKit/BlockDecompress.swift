import Foundation

enum BlockDecompress {

    private static func rgb565(_ c: UInt16) -> (r: Int, g: Int, b: Int) {
        let r5 = Int((c >> 11) & 0x1F)
        let g6 = Int((c >> 5) & 0x3F)
        let b5 = Int(c & 0x1F)
        return ((r5 << 3) | (r5 >> 2), (g6 << 2) | (g6 >> 4), (b5 << 3) | (b5 >> 2))
    }

    private static func colorBlock(
        _ bytes: [UInt8], _ offset: Int, forceFourColour: Bool
    ) -> [(r: UInt8, g: UInt8, b: UInt8, a: UInt8)] {
        let c0 = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
        let c1 = UInt16(bytes[offset + 2]) | (UInt16(bytes[offset + 3]) << 8)
        let bits = UInt32(bytes[offset + 4])
            | (UInt32(bytes[offset + 5]) << 8)
            | (UInt32(bytes[offset + 6]) << 16)
            | (UInt32(bytes[offset + 7]) << 24)

        let e0 = rgb565(c0)
        let e1 = rgb565(c1)

        var palette = [(r: UInt8, g: UInt8, b: UInt8, a: UInt8)](
            repeating: (0, 0, 0, 255), count: 4)
        palette[0] = (UInt8(e0.r), UInt8(e0.g), UInt8(e0.b), 255)
        palette[1] = (UInt8(e1.r), UInt8(e1.g), UInt8(e1.b), 255)

        if forceFourColour || c0 > c1 {
            palette[2] = (UInt8((2 * e0.r + e1.r) / 3),
                          UInt8((2 * e0.g + e1.g) / 3),
                          UInt8((2 * e0.b + e1.b) / 3), 255)
            palette[3] = (UInt8((e0.r + 2 * e1.r) / 3),
                          UInt8((e0.g + 2 * e1.g) / 3),
                          UInt8((e0.b + 2 * e1.b) / 3), 255)
        } else {
            palette[2] = (UInt8((e0.r + e1.r) / 2),
                          UInt8((e0.g + e1.g) / 2),
                          UInt8((e0.b + e1.b) / 2), 255)
            palette[3] = (0, 0, 0, 0)
        }

        var texels = [(r: UInt8, g: UInt8, b: UInt8, a: UInt8)](
            repeating: (0, 0, 0, 0), count: 16)
        for i in 0..<16 {
            let index = Int((bits >> (UInt32(i) * 2)) & 0x3)
            texels[i] = palette[index]
        }
        return texels
    }

    private static func blit(
        _ texels: [(r: UInt8, g: UInt8, b: UInt8, a: UInt8)],
        blockX: Int, blockY: Int,
        width: Int, height: Int,
        into dst: inout [UInt8]
    ) {
        for ty in 0..<4 {
            let y = blockY * 4 + ty
            if y >= height { continue }
            for tx in 0..<4 {
                let x = blockX * 4 + tx
                if x >= width { continue }
                let texel = texels[ty * 4 + tx]
                let di = (y * width + x) * 4
                dst[di] = texel.r
                dst[di + 1] = texel.g
                dst[di + 2] = texel.b
                dst[di + 3] = texel.a
            }
        }
    }

    static func decodeDXT1(_ bytes: [UInt8], offset: Int, width: Int, height: Int) throws -> [UInt8] {
        let blocksX = max(1, (width + 3) / 4)
        let blocksY = max(1, (height + 3) / 4)
        let needed = offset + blocksX * blocksY * 8
        guard bytes.count >= needed else {
            throw VTFError.truncated("DXT1 image needs \(needed) bytes, have \(bytes.count)")
        }
        var dst = [UInt8](repeating: 0, count: width * height * 4)
        var p = offset
        for by in 0..<blocksY {
            for bx in 0..<blocksX {
                let texels = colorBlock(bytes, p, forceFourColour: false)
                blit(texels, blockX: bx, blockY: by, width: width, height: height, into: &dst)
                p += 8
            }
        }
        return dst
    }

    static func decodeDXT3(_ bytes: [UInt8], offset: Int, width: Int, height: Int) throws -> [UInt8] {
        let blocksX = max(1, (width + 3) / 4)
        let blocksY = max(1, (height + 3) / 4)
        let needed = offset + blocksX * blocksY * 16
        guard bytes.count >= needed else {
            throw VTFError.truncated("DXT3 image needs \(needed) bytes, have \(bytes.count)")
        }
        var dst = [UInt8](repeating: 0, count: width * height * 4)
        var p = offset
        for by in 0..<blocksY {
            for bx in 0..<blocksX {
                var texels = colorBlock(bytes, p + 8, forceFourColour: true)
                for i in 0..<16 {
                    let byte = bytes[p + i / 2]
                    let nibble = (i % 2 == 0) ? (byte & 0x0F) : (byte >> 4)
                    texels[i].a = UInt8(nibble) * 17
                }
                blit(texels, blockX: bx, blockY: by, width: width, height: height, into: &dst)
                p += 16
            }
        }
        return dst
    }

    static func decodeDXT5(_ bytes: [UInt8], offset: Int, width: Int, height: Int) throws -> [UInt8] {
        let blocksX = max(1, (width + 3) / 4)
        let blocksY = max(1, (height + 3) / 4)
        let needed = offset + blocksX * blocksY * 16
        guard bytes.count >= needed else {
            throw VTFError.truncated("DXT5 image needs \(needed) bytes, have \(bytes.count)")
        }
        var dst = [UInt8](repeating: 0, count: width * height * 4)
        var p = offset
        for by in 0..<blocksY {
            for bx in 0..<blocksX {
                var texels = colorBlock(bytes, p + 8, forceFourColour: true)

                let a0 = Int(bytes[p])
                let a1 = Int(bytes[p + 1])
                var alpha = [Int](repeating: 0, count: 8)
                alpha[0] = a0
                alpha[1] = a1
                if a0 > a1 {
                    for i in 1...6 {
                        alpha[i + 1] = ((7 - i) * a0 + i * a1) / 7
                    }
                } else {
                    for i in 1...4 {
                        alpha[i + 1] = ((5 - i) * a0 + i * a1) / 5
                    }
                    alpha[6] = 0
                    alpha[7] = 255
                }

                var indexBits: UInt64 = 0
                for i in 0..<6 {
                    indexBits |= UInt64(bytes[p + 2 + i]) << (UInt64(i) * 8)
                }
                for i in 0..<16 {
                    let index = Int((indexBits >> (UInt64(i) * 3)) & 0x7)
                    texels[i].a = UInt8(alpha[index])
                }

                blit(texels, blockX: bx, blockY: by, width: width, height: height, into: &dst)
                p += 16
            }
        }
        return dst
    }
}
