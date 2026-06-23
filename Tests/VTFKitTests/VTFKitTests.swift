import XCTest
import CoreGraphics
import ImageIO
@testable import VTFKit

final class VTFKitTests: XCTestCase {

    private func makeVTF(format: VTFImageFormat, width: Int, height: Int, image: [UInt8]) -> Data {
        var b = [UInt8](repeating: 0, count: 64)
        b[0] = 0x56; b[1] = 0x54; b[2] = 0x46; b[3] = 0x00
        func putU32(_ o: Int, _ v: UInt32) {
            b[o] = UInt8(v & 0xFF)
            b[o + 1] = UInt8((v >> 8) & 0xFF)
            b[o + 2] = UInt8((v >> 16) & 0xFF)
            b[o + 3] = UInt8((v >> 24) & 0xFF)
        }
        func putU16(_ o: Int, _ v: UInt16) {
            b[o] = UInt8(v & 0xFF)
            b[o + 1] = UInt8((v >> 8) & 0xFF)
        }
        putU32(4, 7)
        putU32(8, 1)
        putU32(12, 64)
        putU16(16, UInt16(width))
        putU16(18, UInt16(height))
        putU32(20, 0)
        putU16(24, 1)
        putU16(26, 0)
        putU32(52, UInt32(bitPattern: format.rawValue))
        b[56] = 1
        putU32(57, 0xFFFFFFFF)
        b[61] = 0
        b[62] = 0
        return Data(b) + Data(image)
    }

    func testRejectsNonVTF() {
        let junk = Data([0x00, 0x01, 0x02, 0x03, 0x04])
        XCTAssertThrowsError(try VTFFile(data: junk))
    }

    func testParsesHeader() throws {
        let image = [UInt8](repeating: 0, count: 4 * 4 * 4)
        let data = makeVTF(format: .bgra8888, width: 4, height: 4, image: image)
        let vtf = try VTFFile(data: data)
        XCTAssertEqual(vtf.width, 4)
        XCTAssertEqual(vtf.height, 4)
        XCTAssertEqual(vtf.format, .bgra8888)
        XCTAssertEqual(vtf.versionString, "7.1")
        XCTAssertEqual(vtf.frameCount, 1)
        XCTAssertFalse(vtf.isCubemap)
    }

    func testDecodesBGRA8888() throws {
        var image = [UInt8](repeating: 0, count: 4 * 4 * 4)
        image[0] = 10; image[1] = 20; image[2] = 30; image[3] = 40
        let data = makeVTF(format: .bgra8888, width: 4, height: 4, image: image)
        let vtf = try VTFFile(data: data)
        let decoded = try vtf.decode()

        XCTAssertEqual(decoded.width, 4)
        XCTAssertEqual(decoded.height, 4)
        XCTAssertEqual(decoded.pixels[0], 30)
        XCTAssertEqual(decoded.pixels[1], 20)
        XCTAssertEqual(decoded.pixels[2], 10)
        XCTAssertEqual(decoded.pixels[3], 40)
    }

    func testDecodesRGB888OpaqueAlpha() throws {
        var image = [UInt8](repeating: 0, count: 4 * 4 * 3)
        image[0] = 100; image[1] = 110; image[2] = 120
        let data = makeVTF(format: .rgb888, width: 4, height: 4, image: image)
        let vtf = try VTFFile(data: data)
        let decoded = try vtf.decode()
        XCTAssertEqual(decoded.pixels[0], 100)
        XCTAssertEqual(decoded.pixels[1], 110)
        XCTAssertEqual(decoded.pixels[2], 120)
        XCTAssertEqual(decoded.pixels[3], 255)
    }

    func testDecodesDXT1WhiteBlock() throws {
        var block = [UInt8](repeating: 0, count: 8)
        block[0] = 0xFF; block[1] = 0xFF
        block[2] = 0x00; block[3] = 0x00
        let data = makeVTF(format: .dxt1, width: 4, height: 4, image: block)
        let vtf = try VTFFile(data: data)
        let decoded = try vtf.decode()
        XCTAssertEqual(decoded.width, 4)
        XCTAssertEqual(decoded.height, 4)
        for i in 0..<(4 * 4) {
            XCTAssertEqual(decoded.pixels[i * 4 + 0], 255)
            XCTAssertEqual(decoded.pixels[i * 4 + 1], 255)
            XCTAssertEqual(decoded.pixels[i * 4 + 2], 255)
            XCTAssertEqual(decoded.pixels[i * 4 + 3], 255)
        }
    }

    func testDecodesDXT5OpaqueWhite() throws {
        var block = [UInt8](repeating: 0, count: 16)
        block[0] = 255
        block[1] = 0
        block[8] = 0xFF; block[9] = 0xFF
        block[10] = 0x00; block[11] = 0x00
        let data = makeVTF(format: .dxt5, width: 4, height: 4, image: block)
        let vtf = try VTFFile(data: data)
        let decoded = try vtf.decode()
        for i in 0..<(4 * 4) {
            XCTAssertEqual(decoded.pixels[i * 4 + 0], 255)
            XCTAssertEqual(decoded.pixels[i * 4 + 1], 255)
            XCTAssertEqual(decoded.pixels[i * 4 + 2], 255)
            XCTAssertEqual(decoded.pixels[i * 4 + 3], 255)
        }
    }

    func testDecodesRealSampleIfPresent() throws {
        let sampleURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Samples/deflatecat.vtf")
        guard FileManager.default.fileExists(atPath: sampleURL.path) else {
            throw XCTSkip("real sample not present")
        }
        let data = try Data(contentsOf: sampleURL)
        let vtf = try VTFFile(data: data)
        XCTAssertEqual(vtf.width, 512)
        XCTAssertEqual(vtf.height, 512)
        XCTAssertEqual(vtf.format, .dxt1)
        XCTAssertEqual(vtf.mipmapCount, 10)
        XCTAssertEqual(vtf.versionString, "7.6")

        let img = try vtf.decode()
        XCTAssertEqual(img.width, 512)
        XCTAssertEqual(img.height, 512)

        let first = Array(img.pixels.prefix(4))
        var varied = false
        for i in stride(from: 0, to: img.pixels.count, by: 4) {
            if Array(img.pixels[i..<(i + 4)]) != first { varied = true; break }
        }
        XCTAssertTrue(varied, "decoded image is unexpectedly uniform")
    }

    func testExportsPNG() throws {
        var image = [UInt8](repeating: 0, count: 4 * 4 * 4)
        for i in 0..<(4 * 4) {
            image[i * 4 + 0] = 0
            image[i * 4 + 1] = 0
            image[i * 4 + 2] = 255
            image[i * 4 + 3] = 255
        }
        let data = makeVTF(format: .bgra8888, width: 4, height: 4, image: image)
        let vtf = try VTFFile(data: data)
        let decoded = try vtf.decode()

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("vtfkit-test-\(UUID().uuidString).png")
        try decoded.writePNG(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs[.size] as? Int) ?? 0
        XCTAssertGreaterThan(size, 0)
    }

    func testEncodeUncompressedRoundTrip() throws {
        var px = [UInt8](repeating: 0, count: 2 * 2 * 4)
        px[0] = 10; px[1] = 20; px[2] = 30; px[3] = 255
        px[4] = 200; px[5] = 150; px[6] = 100; px[7] = 128
        let image = RGBAImage(width: 2, height: 2, pixels: px)
        let data = try VTFEncoder.encode(image, options: .init(format: .bgra8888, generateMipmaps: false))

        let vtf = try VTFFile(data: data)
        XCTAssertEqual(vtf.width, 2)
        XCTAssertEqual(vtf.height, 2)
        XCTAssertEqual(vtf.format, .bgra8888)

        let out = try vtf.decode()
        XCTAssertEqual(Array(out.pixels[0..<8]), [10, 20, 30, 255, 200, 150, 100, 128])
    }

    func testEncodeDXT5FlatBlockRoundTrip() throws {
        let count = 8 * 8
        var px = [UInt8](repeating: 0, count: count * 4)
        for i in 0..<count {
            px[i * 4 + 0] = 200
            px[i * 4 + 1] = 100
            px[i * 4 + 2] = 50
            px[i * 4 + 3] = 128
        }
        let image = RGBAImage(width: 8, height: 8, pixels: px)
        let data = try VTFEncoder.encode(image, options: .init(format: .dxt5, generateMipmaps: true))

        let vtf = try VTFFile(data: data)
        XCTAssertEqual(vtf.format, .dxt5)
        XCTAssertGreaterThan(vtf.mipmapCount, 1)

        let out = try vtf.decode()
        XCTAssertEqual(out.width, 8)
        XCTAssertEqual(out.height, 8)
        XCTAssertEqual(Int(out.pixels[3]), 128)
        XCTAssertEqual(Double(out.pixels[0]), 200, accuracy: 8)
        XCTAssertEqual(Double(out.pixels[1]), 100, accuracy: 8)
        XCTAssertEqual(Double(out.pixels[2]), 50, accuracy: 8)
    }

    func testExportFormats() throws {
        var px = [UInt8](repeating: 0, count: 4 * 4 * 4)
        for i in 0..<(4 * 4) {
            px[i * 4 + 0] = 255; px[i * 4 + 3] = 255
        }
        let image = RGBAImage(width: 4, height: 4, pixels: px)
        for format in ImageExportFormat.allCases {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("vtfkit-\(UUID().uuidString).\(format.fileExtension)")
            try image.write(to: url, as: format)
            defer { try? FileManager.default.removeItem(at: url) }
            let size = (try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
            XCTAssertGreaterThan(size, 0, "\(format) export was empty")
        }
    }

    private func loadPNG(_ url: URL) -> RGBAImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let w = cg.width, h = cg.height
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        buf.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h,
                                bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return RGBAImage(width: w, height: h, pixels: buf)
    }

    func testEncodeRealSampleRoundTripIfPresent() throws {
        let dir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Samples")
        let png = dir.appendingPathComponent("deflatecat.png")
        guard FileManager.default.fileExists(atPath: png.path),
              let img = loadPNG(png) else {
            throw XCTSkip("sample PNG not present")
        }
        let data = try VTFEncoder.encode(img, options: .init(format: .dxt5, generateMipmaps: true))
        let vtf = try VTFFile(data: data)
        XCTAssertEqual(vtf.width, img.width)
        XCTAssertEqual(vtf.format, .dxt5)
        let out = try vtf.decode()
        XCTAssertEqual(out.width, img.width)
        XCTAssertEqual(out.height, img.height)
        try out.write(to: dir.appendingPathComponent("deflatecat_roundtrip.png"), as: .png)
    }

    func testParsesVMT() throws {
        let text = """
        "VertexLitGeneric"
        {
            "$basetexture" "models/weapons/foo"
            "$bumpmap" "models/weapons/foo_normal"
            "Proxies"
            {
                "AnimatedTexture" { "animatedtexturevar" "$basetexture" }
            }
        }
        """
        let m = try VMTMaterial(text: text)
        XCTAssertEqual(m.shader, "VertexLitGeneric")
        XCTAssertEqual(m.baseTexture, "models/weapons/foo")
        XCTAssertEqual(m.value(for: "$BumpMap"), "models/weapons/foo_normal")
        XCTAssertGreaterThanOrEqual(m.fields.count, 3)
    }
}
