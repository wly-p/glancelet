// Draws the app icon: swift scripts/make-icon.swift Resources/AppIcon.icns
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func icon(_ pixels: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let g = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let k = CGFloat(pixels) / 1024
    g.translateBy(x: 0, y: CGFloat(pixels))
    g.scaleBy(x: k, y: -k)

    // Apple's grid: a tile of 824 on a canvas of 1024.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    g.saveGState()
    g.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 24 * k, color: color(0, 0.35))
    g.addPath(tile)
    g.setFillColor(color(0x24304A))
    g.fillPath()
    g.restoreGState()
    g.saveGState()
    g.addPath(tile)
    g.clip()
    let shades = CGGradient(colorsSpace: space, colors: [color(0x4A6190), color(0x202C47)] as CFArray, locations: [0, 1])!
    g.drawLinearGradient(shades, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    g.restoreGState()

    for x in [CGFloat(352), 672] {
        g.addPath(CGPath(roundedRect: CGRect(x: x - 128, y: 342, width: 256, height: 340), cornerWidth: 102, cornerHeight: 102, transform: nil))
        g.setFillColor(color(0x66D0FF))
        g.fillPath()
        g.setFillColor(color(0x0B0E14))
        g.fillEllipse(in: CGRect(x: x - 14, y: 390, width: 120, height: 120))
    }
    return g.makeImage()!
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let set = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let png = NSBitmapImageRep(cgImage: icon(points * scale)).representation(using: .png, properties: [:])!
        try png.write(to: set.appending(path: "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
    }
}
let tool = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", "-o", output.path, set.path])
tool.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
