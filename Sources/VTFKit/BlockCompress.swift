import Foundation

enum BlockCompress {

    private static func to565(_ r: Int, _ g: Int, _ b: Int) -> UInt16 {
        let r5 = (r * 31 + 127) / 255
        let g6 = (g * 63 + 127) / 255
        let b5 = (b * 31 + 127) / 255
        return UInt16((r5 << 11) | (g6 << 5) | b5)
    }

    private static func expand565(_ c: UInt16) -> (Int, Int, Int) {
        let r5 = Int((c >> 11) & 0x1F)
        let g6 = Int((c >> 5) & 0x3F)
        let b5 = Int(c & 0x1F)
        return ((r5 << 3) | (r5 >> 2), (g6 << 2) | (g6 >> 4), (b5 << 3) | (b5 >> 2))
    }

    private static func colorBlock(_ texels: [(r: Int, g: Int, b: Int)]) -> [UInt8] {
        var minR = 255, minG = 255, minB = 255
        var maxR = 0, maxG = 0, maxB = 0
        for t in texels {
            minR = min(minR, t.r); maxR = max(maxR, t.r)
            minG = min(minG, t.g); maxG = max(maxG, t.g)
            minB = min(minB, t.b); maxB = max(maxB, t.b)
        }

        var c0 = to565(maxR, maxG, maxB)
        var c1 = to565(minR, minG, minB)
        if c0 < c1 { swap(&c0, &c1) }

        let e0 = expand565(c0)
        let e1 = expand565(c1)
        var palette = [(Int, Int, Int)](repeating: (0, 0, 0), count: 4)
        palette[0] = e0
        palette[1] = e1
        palette[2] = ((2 * e0.0 + e1.0) / 3, (2 * e0.1 + e1.1) / 3, (2 * e0.2 + e1.2) / 3)
        palette[3] = ((e0.0 + 2 * e1.0) / 3, (e0.1 + 2 * e1.1) / 3, (e0.2 + 2 * e1.2) / 3)

        var bits: UInt32 = 0
        for i in 0..<16 {
            let t = texels[i]
            var best = 0
            var bestDist = Int.max
            for p in 0..<4 {
                let dr = t.r - palette[p].0
                let dg = t.g - palette[p].1
                let db = t.b - palette[p].2
                let dist = dr * dr + dg * dg + db * db
                if dist < bestDist { bestDist = dist; best = p }
            }
            bits |= UInt32(best) << (UInt32(i) * 2)
        }

        return [
            UInt8(c0 & 0xFF), UInt8((c0 >> 8) & 0xFF),
            UInt8(c1 & 0xFF), UInt8((c1 >> 8) & 0xFF),
            UInt8(bits & 0xFF), UInt8((bits >> 8) & 0xFF),
            UInt8((bits >> 16) & 0xFF), UInt8((bits >> 24) & 0xFF),
        ]
    }

    private static func alphaBlock(_ alphas: [Int]) -> [UInt8] {
        let a0 = alphas.max() ?? 0
        let a1 = alphas.min() ?? 0

        var table = [Int](repeating: 0, count: 8)
        table[0] = a0
        table[1] = a1
        if a0 > a1 {
            for i in 1...6 { table[i + 1] = ((7 - i) * a0 + i * a1) / 7 }
        } else {
            table[0] = a0
            table[1] = a1
        }

        var indexBits: UInt64 = 0
        for i in 0..<16 {
            var best = 0
            var bestDist = Int.max
            for t in 0..<8 {
                let d = abs(alphas[i] - table[t])
                if d < bestDist { bestDist = d; best = t }
            }
            indexBits |= UInt64(best) << (UInt64(i) * 3)
        }

        var out = [UInt8(a0), UInt8(a1)]
        for i in 0..<6 {
            out.append(UInt8((indexBits >> (UInt64(i) * 8)) & 0xFF))
        }
        return out
    }

    private static func gatherBlock(
        _ rgba: [UInt8], width: Int, height: Int, bx: Int, by: Int
    ) -> (rgb: [(r: Int, g: Int, b: Int)], alpha: [Int]) {
        var rgb = [(r: Int, g: Int, b: Int)](repeating: (0, 0, 0), count: 16)
        var alpha = [Int](repeating: 255, count: 16)
        for ty in 0..<4 {
            for tx in 0..<4 {
                let x = min(bx * 4 + tx, width - 1)
                let y = min(by * 4 + ty, height - 1)
                let s = (y * width + x) * 4
                let i = ty * 4 + tx
                rgb[i] = (Int(rgba[s]), Int(rgba[s + 1]), Int(rgba[s + 2]))
                alpha[i] = Int(rgba[s + 3])
            }
        }
        return (rgb, alpha)
    }

    static func encodeDXT1(_ rgba: [UInt8], width: Int, height: Int) -> [UInt8] {
        let bx = max(1, (width + 3) / 4)
        let by = max(1, (height + 3) / 4)
        var out = [UInt8]()
        out.reserveCapacity(bx * by * 8)
        for y in 0..<by {
            for x in 0..<bx {
                let block = gatherBlock(rgba, width: width, height: height, bx: x, by: y)
                out.append(contentsOf: colorBlock(block.rgb))
            }
        }
        return out
    }

    static func encodeDXT5(_ rgba: [UInt8], width: Int, height: Int) -> [UInt8] {
        let bx = max(1, (width + 3) / 4)
        let by = max(1, (height + 3) / 4)
        var out = [UInt8]()
        out.reserveCapacity(bx * by * 16)
        for y in 0..<by {
            for x in 0..<bx {
                let block = gatherBlock(rgba, width: width, height: height, bx: x, by: y)
                out.append(contentsOf: alphaBlock(block.alpha))
                out.append(contentsOf: colorBlock(block.rgb))
            }
        }
        return out
    }
}
