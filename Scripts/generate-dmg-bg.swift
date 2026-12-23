import AppKit
import CoreGraphics
import Foundation

// Generates crisp, mathematically aligned 1x (600x380 @ 72 DPI) and 2x (1200x760 @ 144 DPI)
// DMG background images using native CoreGraphics & SF Pro, then combines them into a
// HiDPI multi-representation TIFF via tiffutil for razor-sharp Finder rendering.

let logicalW: CGFloat = 600
let logicalH: CGFloat = 380

// Icon anchor positions (must match Scripts/make-dmg.sh exactly, in top-down Finder coords)
let leftIconCenter  = CGPoint(x: 165, y: 190)
let rightIconCenter = CGPoint(x: 435, y: 190)

struct Star {
    let x: CGFloat
    let y: CGFloat
    let r: CGFloat
    let alpha: CGFloat
}

// Deterministic seeded RNG so builds are 100% reproducible
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }
}

func makeExclusionRects() -> [CGRect] {
    [
        // Title & subtitle zone
        CGRect(x: 160, y: 34, width: 280, height: 76),
        // Bottom footer zone
        CGRect(x: 160, y: 300, width: 280, height: 42),
        // Left icon + label
        CGRect(x: leftIconCenter.x - 66, y: leftIconCenter.y - 62, width: 132, height: 146),
        // Right icon + label
        CGRect(x: rightIconCenter.x - 66, y: rightIconCenter.y - 62, width: 132, height: 146),
        // Arrow path corridor
        CGRect(x: 222, y: 158, width: 156, height: 64)
    ]
}

func generateStars(count: Int) -> [Star] {
    var rng = SplitMix64(state: 0x4C554E41525F3130) // "LUNAR_10"
    let exclusions = makeExclusionRects()
    var stars: [Star] = []
    stars.reserveCapacity(count)

    while stars.count < count {
        let x = CGFloat.random(in: 14...(logicalW - 14), using: &rng)
        let y = CGFloat.random(in: 14...(logicalH - 14), using: &rng)
        let p = CGPoint(x: x, y: y)
        if exclusions.contains(where: { $0.contains(p) }) { continue }
        let t = CGFloat.random(in: 0...1, using: &rng)
        let r: CGFloat = t > 0.92 ? CGFloat.random(in: 1.35...1.85, using: &rng)
                       : t > 0.65 ? CGFloat.random(in: 0.85...1.25, using: &rng)
                       : CGFloat.random(in: 0.45...0.75, using: &rng)
        let alpha = CGFloat.random(in: 0.22...0.78, using: &rng)
        stars.append(Star(x: x, y: y, r: r, alpha: alpha))
    }
    return stars
}

func drawStarGlow(ctx: CGContext, at pt: CGPoint, coreRadius: CGFloat, glowRadius: CGFloat, alpha: CGFloat) {
    let cs = CGColorSpaceCreateDeviceRGB()
    let colors = [
        NSColor(calibratedRed: 0.90, green: 0.93, blue: 1.0, alpha: alpha * 0.55).cgColor,
        NSColor(calibratedRed: 0.65, green: 0.72, blue: 0.98, alpha: alpha * 0.16).cgColor,
        NSColor(calibratedRed: 0.55, green: 0.62, blue: 0.95, alpha: 0.0).cgColor
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.35, 1.0]) {
        ctx.drawRadialGradient(grad, startCenter: pt, startRadius: 0, endCenter: pt, endRadius: glowRadius, options: [])
    }
    ctx.setFillColor(NSColor(calibratedRed: 0.96, green: 0.97, blue: 1.0, alpha: min(1.0, alpha * 1.15)).cgColor)
    ctx.fillEllipse(in: CGRect(x: pt.x - coreRadius, y: pt.y - coreRadius, width: coreRadius * 2, height: coreRadius * 2))
}

func drawCenteredText(_ text: String, yTopDown: CGFloat, font: NSFont, color: NSColor, tracking: CGFloat = 0, in ctx: CGContext) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .kern: tracking
    ]
    let attrStr = NSAttributedString(string: text, attributes: attrs)
    let size = attrStr.size()
    // Draw in un-flipped AppKit coordinates so glyphs are upright and razor sharp
    ctx.saveGState()
    ctx.translateBy(x: 0, y: logicalH)
    ctx.scaleBy(x: 1, y: -1)
    let x = (logicalW - size.width) / 2.0
    let yBottomUp = logicalH - yTopDown - size.height / 2.0
    attrStr.draw(at: NSPoint(x: x, y: yBottomUp))
    ctx.restoreGState()
}

func render(scale: Int, outputURL: URL) throws {
    let pxW = Int(logicalW) * scale
    let pxH = Int(logicalH) * scale

    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pxW,
        pixelsHigh: pxH,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "GenerateDMGBG", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to allocate bitmap"])
    }

    // Encode exact physical size so 1x=600x380pt (72 DPI) and 2x=600x380pt (144 DPI)
    rep.size = NSSize(width: logicalW, height: logicalH)

    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "GenerateDMGBG", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to create graphics context"])
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // Flip to top-down coordinate system matching Finder window coordinates
    ctx.translateBy(x: 0, y: logicalH)
    ctx.scaleBy(x: 1, y: -1)

    let cs = CGColorSpaceCreateDeviceRGB()

    // 1. Deep midnight-navy base gradient
    let bgColors = [
        NSColor(calibratedRed: 0.043, green: 0.055, blue: 0.110, alpha: 1.0).cgColor, // #0B0E1C
        NSColor(calibratedRed: 0.067, green: 0.082, blue: 0.165, alpha: 1.0).cgColor, // #11152A
        NSColor(calibratedRed: 0.039, green: 0.047, blue: 0.094, alpha: 1.0).cgColor  // #0A0C18
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: 0, y: 0),
            end: CGPoint(x: 0, y: logicalH),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }

    // Subtle indigo nebula glow behind constellation corridor
    let haloColors = [
        NSColor(calibratedRed: 0.32, green: 0.36, blue: 0.72, alpha: 0.16).cgColor,
        NSColor(calibratedRed: 0.20, green: 0.23, blue: 0.50, alpha: 0.05).cgColor,
        NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.15, alpha: 0.0).cgColor
    ] as CFArray
    if let halo = CGGradient(colorsSpace: cs, colors: haloColors, locations: [0.0, 0.5, 1.0]) {
        ctx.drawRadialGradient(
            halo,
            startCenter: CGPoint(x: 300, y: 186),
            startRadius: 0,
            endCenter: CGPoint(x: 300, y: 186),
            endRadius: 230,
            options: [.drawsBeforeStartLocation]
        )
    }

    // 2. Background starfield (strictly outside text/icon zones)
    for s in generateStars(count: 115) {
        if s.r >= 1.25 {
            drawStarGlow(ctx: ctx, at: CGPoint(x: s.x, y: s.y), coreRadius: s.r * 0.75, glowRadius: s.r * 3.8, alpha: s.alpha)
        } else {
            ctx.setFillColor(NSColor(calibratedRed: 0.88, green: 0.91, blue: 1.0, alpha: s.alpha).cgColor)
            ctx.fillEllipse(in: CGRect(x: s.x - s.r, y: s.y - s.r, width: s.r * 2, height: s.r * 2))
        }
    }

    // 3. Decorative side constellations (subtle depth, clear of icons)
    let sideLines: [[CGPoint]] = [
        [CGPoint(x: 38, y: 268), CGPoint(x: 68, y: 238), CGPoint(x: 88, y: 292)],
        [CGPoint(x: 526, y: 118), CGPoint(x: 544, y: 176), CGPoint(x: 518, y: 244), CGPoint(x: 556, y: 274)]
    ]
    ctx.setStrokeColor(NSColor(calibratedRed: 0.76, green: 0.82, blue: 1.0, alpha: 0.22).cgColor)
    ctx.setLineWidth(0.75)
    for poly in sideLines {
        ctx.beginPath()
        ctx.move(to: poly[0])
        for pt in poly.dropFirst() { ctx.addLine(to: pt) }
        ctx.strokePath()
        for pt in poly {
            drawStarGlow(ctx: ctx, at: pt, coreRadius: 1.4, glowRadius: 5.5, alpha: 0.55)
        }
    }

    // 4. Subtle framing rings centered behind both icon slots (helps visual alignment)
    for center in [leftIconCenter, rightIconCenter] {
        let ringRect = CGRect(x: center.x - 58, y: center.y - 58, width: 116, height: 116)
        ctx.saveGState()
        ctx.setStrokeColor(NSColor(calibratedRed: 0.75, green: 0.82, blue: 1.0, alpha: 0.14).cgColor)
        ctx.setLineWidth(0.9)
        ctx.setLineDash(phase: 0, lengths: [3, 4])
        ctx.strokeEllipse(in: ringRect)
        ctx.restoreGState()
    }

    // 5. Primary constellation bridge connecting Lunar.app -> Applications
    let pathNodes: [CGPoint] = [
        CGPoint(x: 230, y: 190),
        CGPoint(x: 262, y: 174),
        CGPoint(x: 298, y: 196),
        CGPoint(x: 334, y: 178),
        CGPoint(x: 368, y: 190)
    ]

    // Faint upper/lower constellation spur stars
    let spurs: [(CGPoint, CGPoint)] = [
        (pathNodes[1], CGPoint(x: 244, y: 132)),
        (pathNodes[2], CGPoint(x: 292, y: 254)),
        (pathNodes[3], CGPoint(x: 356, y: 128))
    ]
    ctx.setStrokeColor(NSColor(calibratedRed: 0.78, green: 0.84, blue: 1.0, alpha: 0.20).cgColor)
    ctx.setLineWidth(0.75)
    for (a, b) in spurs {
        ctx.beginPath()
        ctx.move(to: a)
        ctx.addLine(to: b)
        ctx.strokePath()
        drawStarGlow(ctx: ctx, at: b, coreRadius: 1.4, glowRadius: 5.5, alpha: 0.50)
    }

    // Dashed glowing path between Lunar.app and Applications
    ctx.saveGState()
    ctx.setStrokeColor(NSColor(calibratedRed: 0.88, green: 0.92, blue: 1.0, alpha: 0.68).cgColor)
    ctx.setLineWidth(1.35)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineDash(phase: 0, lengths: [4.0, 4.5])
    ctx.beginPath()
    ctx.move(to: pathNodes[0])
    for pt in pathNodes.dropFirst() { ctx.addLine(to: pt) }
    ctx.strokePath()
    ctx.restoreGState()

    // Crisp chevron arrowhead pointing at Applications
    let tip = pathNodes.last!
    ctx.saveGState()
    ctx.setStrokeColor(NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: 0.95).cgColor)
    ctx.setLineWidth(1.75)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: tip.x - 9, y: tip.y - 6.5))
    ctx.addLine(to: CGPoint(x: tip.x + 1, y: tip.y))
    ctx.addLine(to: CGPoint(x: tip.x - 9, y: tip.y + 6.5))
    ctx.strokePath()
    ctx.restoreGState()

    // Star nodes along the bridge
    for (i, pt) in pathNodes.enumerated() {
        let isEndpoint = (i == 0 || i == pathNodes.count - 1)
        drawStarGlow(
            ctx: ctx,
            at: pt,
            coreRadius: isEndpoint ? 2.6 : 2.1,
            glowRadius: isEndpoint ? 11.0 : 8.0,
            alpha: isEndpoint ? 0.95 : 0.80
        )
    }

    // 6. Razor-sharp SF Pro typography
    let titleFont = NSFont.systemFont(ofSize: 30, weight: .semibold)
    let subtitleFont = NSFont.systemFont(ofSize: 12.5, weight: .regular)
    let footerFont = NSFont.systemFont(ofSize: 10.5, weight: .regular)

    drawCenteredText(
        "Lunar.",
        yTopDown: 58,
        font: titleFont,
        color: NSColor(calibratedRed: 0.97, green: 0.98, blue: 1.0, alpha: 0.98),
        tracking: -0.6,
        in: ctx
    )
    drawCenteredText(
        "Drag Lunar to Applications to install",
        yTopDown: 88,
        font: subtitleFont,
        color: NSColor(calibratedRed: 0.78, green: 0.82, blue: 0.94, alpha: 0.78),
        tracking: 0.1,
        in: ctx
    )
    drawCenteredText(
        "macOS 26+  ·  Apple Silicon  ·  Apache 2.0",
        yTopDown: 320,
        font: footerFont,
        color: NSColor(calibratedRed: 0.70, green: 0.75, blue: 0.88, alpha: 0.56),
        tracking: 0.25,
        in: ctx
    )

    NSGraphicsContext.restoreGraphicsState()

    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "GenerateDMGBG", code: 3, userInfo: [NSLocalizedDescriptionKey: "PNG encoding failed"])
    }
    try pngData.write(to: outputURL)
}

let args = CommandLine.arguments
let outDir = args.count > 1 ? URL(fileURLWithPath: args[1]) : URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let url1x = outDir.appendingPathComponent("dmg-background.png")
let url2x = outDir.appendingPathComponent("dmg-background@2x.png")
let urlTIFF = outDir.appendingPathComponent("dmg-background.tiff")

try render(scale: 1, outputURL: url1x)
try render(scale: 2, outputURL: url2x)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
proc.arguments = ["-cathidpicheck", url1x.path, url2x.path, "-out", urlTIFF.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    throw NSError(domain: "GenerateDMGBG", code: Int(proc.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "tiffutil failed"])
}

print("Generated \(url1x.path), \(url2x.path), and \(urlTIFF.path)")
