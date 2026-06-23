import AppKit
import CoreGraphics
import VTFKit

enum ImageImport {
    static let extensions: Set<String> = ["png", "jpg", "jpeg", "tif", "tiff", "bmp", "gif"]

    static func loadRGBA(from url: URL) -> RGBAImage? {
        guard let nsImage = NSImage(contentsOf: url),
              let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return nil
        }
        return rgba(from: cg)
    }

    static func rgba(from cg: CGImage) -> RGBAImage? {
        let w = cg.width
        let h = cg.height
        guard w > 0, h > 0 else { return nil }

        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        let ok = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(
                data: raw.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w * 4,
                space: space, bitmapInfo: info
            ) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }

        for i in 0..<(w * h) {
            let a = buffer[i * 4 + 3]
            if a > 0 && a < 255 {
                for c in 0..<3 {
                    let v = Int(buffer[i * 4 + c]) * 255 / Int(a)
                    buffer[i * 4 + c] = UInt8(min(255, v))
                }
            }
        }
        return RGBAImage(width: w, height: h, pixels: buffer)
    }
}
