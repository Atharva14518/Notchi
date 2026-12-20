import AppKit
import ImageIO
import PDFKit
import CoreText
import UniformTypeIdentifiers

// Deterministic, generated content only. No user documents are used in benchmarks.
let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Tests/Fixtures")
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
func image(_ name: String, type: UTType, width: Int, height: Int, photo: Bool) throws -> CGImage {
    let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let p = c.data!.assumingMemoryBound(to: UInt8.self)
    var r: UInt32 = 1234
    for y in 0..<height { for x in 0..<width {
        let i = (y * width + x) * 4
        r = 1664525 &* r &+ 1013904223
        for k in 0..<3 {
            p[i+k] = photo ? UInt8(clamping: (x * (k+1) / 16 + y / 12 + Int(r >> 27)) % 256)
                : UInt8([25, 20, 42][k] + ((x / 100 + y / 100) % 3) * 50)
        }
        p[i+3] = 255
    } }
    let img = c.makeImage()!
    let encoder = CGImageDestinationCreateWithURL(root.appendingPathComponent(name) as CFURL, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(encoder, img, [kCGImageDestinationLossyCompressionQuality: 0.98] as CFDictionary)
    guard CGImageDestinationFinalize(encoder) else { fatalError("Fixture image encoder unavailable: \(type)") }
    return img
}
let photo = try image("large.jpg", type: .jpeg, width: 3200, height: 2400, photo: true)
_ = try image("screenshot.png", type: .png, width: 1600, height: 1000, photo: false)
_ = try image("photo.heic", type: .heic, width: 1600, height: 1200, photo: true)
func pdf(_ name: String, pages: Int, draw: (CGContext, Int) -> Void) {
    var box = CGRect(x: 0, y: 0, width: 612, height: 792)
    let c = CGContext(root.appendingPathComponent(name) as CFURL, mediaBox: &box, nil)!
    for i in 0..<pages { c.beginPDFPage(nil); draw(c, i); c.endPDFPage() }; c.closePDF()
}
func line(_ text: String, at point: CGPoint, in c: CGContext, size: CGFloat = 10) {
    c.textPosition = point
    CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text,
        attributes: [.font: NSFont.systemFont(ofSize: size)])), c)
}
var random: UInt32 = 821
pdf("text-heavy.pdf", pages: 185) { c, page in
    for row in 0..<65 {
        var words = "Field notes \(page + 1). "
        for _ in 0..<12 { random = 1664525 &* random &+ 1013904223; words += String(random % 100000, radix: 16) + " " }
        line(words, at: CGPoint(x: 24, y: 755 - row * 11), in: c)
    }
}
pdf("scanned.pdf", pages: 2) { c, i in
    c.draw(photo, in: CGRect(x: 0, y: 0, width: 612, height: 792))
    line("Scanned page \(i + 1)", at: CGPoint(x: 40, y: 730), in: c, size: 30)
}
pdf("vector-slides.pdf", pages: 6) { c, i in
    for j in 0..<120 {
        c.setFillColor(CGColor(srgbRed: Double(j % 3) / 3, green: 0.4, blue: 0.8, alpha: 0.3))
        c.fillEllipse(in: CGRect(x: (j * 37) % 540, y: (j * 53) % 720, width: 55, height: 55))
    }
    line("Vector slide \(i + 1)", at: CGPoint(x: 50, y: 730), in: c, size: 24)
}
pdf("optimized.pdf", pages: 1) { c, _ in line("Already efficient. Keep text selectable.", at: CGPoint(x: 40, y: 700), in: c) }
print("Generated PDF and image fixtures")
