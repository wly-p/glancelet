import AppKit

/// Draws into a frame with a top-left origin. Shapes are thresholded to 1 bit.
public struct Canvas {
    public private(set) var frame: Frame

    public init(_ frame: Frame = Frame()) { self.frame = frame }

    public var width: Int { frame.width }
    public var height: Int { frame.height }

    public mutating func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ on: Bool = true) {
        guard w > 0, h > 0 else { return }
        for py in y..<y + h { for px in x..<x + w { frame[px, py] = on } }
    }

    public mutating func invert(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        for py in y..<y + h { for px in x..<x + w { frame[px, py].toggle() } }
    }

    /// Runs Core Graphics drawing and merges the result, lighting or clearing pixels.
    public mutating func draw(_ on: Bool = true, _ body: (CGContext) -> Void) {
        let (w, h) = (width, height)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.setStrokeColor(gray: 1, alpha: 1)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        body(ctx)
        guard let data = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return }
        for y in 0..<h { for x in 0..<w where data[y * w + x] >= 118 { frame[x, y] = on } }
    }

    public mutating func roundedRect(_ rect: CGRect, radius: CGFloat, _ on: Bool = true) {
        let r = min(radius, rect.width / 2, rect.height / 2)
        draw(on) { $0.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)); $0.fillPath() }
    }

    public enum Align { case left, center, right }

    public static func textWidth(_ text: String, _ font: NSFont) -> CGFloat {
        CTLineGetTypographicBounds(line(text, font), nil, nil, nil)
    }

    /// Draws one line with its baseline at `y`.
    public mutating func text(_ text: String, x: CGFloat, baseline y: CGFloat, font: NSFont, align: Align = .left, on: Bool = true) {
        let line = Self.line(text, font), w = Self.textWidth(text, font)
        let left = (align == .left ? x : align == .center ? x - w / 2 : x - w).rounded()
        draw(on) { ctx in
            // Smoothing thickens strokes, which would spoil a pixel font.
            if font == Fonts.pixel { ctx.setShouldAntialias(false); ctx.setShouldSmoothFonts(false) }
            ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            ctx.textPosition = CGPoint(x: left, y: y)
            CTLineDraw(line, ctx)
        }
    }

    private static func line(_ text: String, _ font: NSFont) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .init(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)]))
    }
}

public enum Fonts {
    public static func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let base = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }
    public static let label = rounded(13, .semibold)
    /// Dense scripts need a font drawn for the pixel grid; outlines blur into blobs at this size.
    public static func small(for text: String) -> NSFont {
        guard text.unicodeScalars.contains(where: { $0.value >= 0x2E80 }) else { return .systemFont(ofSize: 11, weight: .semibold) }
        return pixel ?? NSFont(name: "PingFangTC-Regular", size: 12) ?? .systemFont(ofSize: 12)
    }

    /// Cubic 11, whose dots land exactly on pixels at 12 points.
    static let pixel: NSFont? = {
        // The app bundle, or the package folder when running the tool or the tests.
        let folders = [Bundle.main.resourceURL, URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appending(path: "Resources")]
        for folder in folders.compactMap({ $0 }) {
            let url = folder.appending(path: "Fonts/Cubic_11.ttf")
            if let found = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor], let first = found.first {
                return CTFontCreateWithFontDescriptor(first, 12, nil) as NSFont
            }
        }
        return nil
    }()
}
