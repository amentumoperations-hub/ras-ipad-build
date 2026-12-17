import SwiftUI
import CoreGraphics

// ==========================================================================
// Package fill patterns, drawn natively.
//
// The web build paints these as CSS background layers; this is the same 20
// patterns redrawn with Canvas, keeping the CSS sizes (16px stripes, 34px
// dot tiles, 44px checker…) so a fill looks the same on both. The grainy
// ones overlay a generated, tiling noise texture in place of the SVG
// feTurbulence tile.
//
// Every pattern is a pure function of the colour list:
//   * blends / bands cycle through every colour
//   * figure-on-ground patterns (dots, grid, chevron…) use the first colour
//     as the background and the rest as the marks
//   * a single colour gets a derived contrast partner so it still reads
// ==========================================================================

struct PatternFill: View {
    let pattern: String
    let colors: [String]

    var body: some View {
        Canvas { ctx, size in
            PatternRenderer.draw(pattern, colors: colors, in: ctx, size: size)
        }
    }
}

enum PatternRenderer {
    static func draw(_ id: String, colors raw: [String], in ctx: GraphicsContext, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let colors = Hex.normalizeColors(raw)
        let rect = CGRect(origin: .zero, size: size)

        switch id {
        case "blend":
            fillLinear(ctx, rect, angle: 135, ramp(colors))

        case "blend-radial":
            let center = CGPoint(x: rect.width * 0.3, y: rect.height * 0.25)
            ctx.fill(Path(rect), with: .radialGradient(
                Gradient(colors: ramp(colors).map(col)),
                center: center, startRadius: 0, endRadius: farthestCorner(center, rect)))

        case "blend-conic":
            let list = ramp(colors)
            // CSS "from 210deg" (0 = up) is 120° in SwiftUI (0 = right).
            ctx.fill(Path(rect), with: .conicGradient(
                Gradient(colors: (list + [list[0]]).map(col)),
                center: CGPoint(x: rect.midX, y: rect.midY), angle: .degrees(120)))

        case "mesh":
            let list = ramp(colors)
            let spots: [(CGFloat, CGFloat)] = [(0.18, 0.22), (0.82, 0.18), (0.24, 0.82),
                                               (0.80, 0.76), (0.50, 0.48), (0.08, 0.55)]
            ctx.fill(Path(rect), with: .color(col(list[0])))
            // CSS paints the first layer on top, so draw back to front.
            for (i, hex) in list.enumerated().reversed() {
                let spot = spots[i % spots.count]
                let center = CGPoint(x: rect.width * spot.0, y: rect.height * spot.1)
                let rgb = RGB(hex)
                ctx.fill(Path(rect), with: .radialGradient(
                    Gradient(colors: [rgb.color(0.95), rgb.color(0)]),
                    center: center, startRadius: 0, endRadius: farthestCorner(center, rect) * 0.62))
            }

        case "marble":
            grainy(ctx, rect, colors, frequency: 0.014, octaves: 4, opacity: 0.8, tile: 220, blend: .softLight, angle: 120)
        case "grain-fine":
            grainy(ctx, rect, colors, frequency: 0.9, octaves: 3, opacity: 0.5, tile: 140, blend: .overlay)
        case "grain-coarse":
            grainy(ctx, rect, colors, frequency: 0.32, octaves: 2, opacity: 0.68, tile: 180, blend: .overlay)
        case "static":
            grainy(ctx, rect, colors, frequency: 1.4, octaves: 1, opacity: 0.85, tile: 90, blend: .hardLight)

        case "speckle":
            fillGround(ctx, rect, colors)
            let tiles: [(CGFloat, CGFloat)] = [(29, 23), (37, 31), (23, 41), (43, 27), (31, 37)]
            let spots: [(CGFloat, CGFloat)] = [(0.12, 0.34), (0.68, 0.18), (0.40, 0.72), (0.84, 0.60), (0.22, 0.88)]
            for (i, hex) in figures(colors).enumerated().reversed() {
                let tile = tiles[i % tiles.count]
                let spot = spots[i % spots.count]
                var path = Path()
                var y: CGFloat = 0
                while y < rect.height {
                    var x: CGFloat = 0
                    while x < rect.width {
                        let c = CGPoint(x: x + tile.0 * spot.0, y: y + tile.1 * spot.1)
                        path.addEllipse(in: CGRect(x: c.x - 1.9, y: c.y - 1.9, width: 3.8, height: 3.8))
                        x += tile.0
                    }
                    y += tile.1
                }
                ctx.fill(path, with: .color(col(hex)))
            }

        case "stripes-diagonal":
            bands(ctx, rect, angle: 45, ramp(colors), band: 16)
        case "bands-vertical":
            bands(ctx, rect, angle: 90, ramp(colors), band: 24)
        case "bands-horizontal":
            bands(ctx, rect, angle: 0, ramp(colors), band: 24)

        case "pinstripe":
            fillGround(ctx, rect, colors)
            let figs = figures(colors)
            let band: CGFloat = 13
            let marks = figs.enumerated().map { i, hex in
                (col(hex), CGFloat(i) * band + band - 3, CGFloat(i + 1) * band)
            }
            repeating(ctx, rect, angle: 90, period: band * CGFloat(figs.count), marks: marks)

        case "checker":
            checker(ctx, rect, ramp(colors))

        case "dots":
            fillGround(ctx, rect, colors)
            let offsets: [(CGFloat, CGFloat)] = [(0, 0), (17, 17), (9, 25), (25, 9), (13, 4), (4, 13)]
            for (i, hex) in figures(colors).enumerated().reversed() {
                let off = offsets[i % offsets.count]
                var path = Path()
                var y = off.1 - 34
                while y < rect.height {
                    var x = off.0 - 34
                    while x < rect.width {
                        path.addEllipse(in: CGRect(x: x + 17 - 6, y: y + 17 - 6, width: 12, height: 12))
                        x += 34
                    }
                    y += 34
                }
                ctx.fill(path, with: .color(col(hex)))
            }

        case "grid":
            fillGround(ctx, rect, colors)
            let figs = figures(colors)
            let a = col(figs[0])
            let b = col(figs.count > 1 ? figs[1] : figs[0])
            repeating(ctx, rect, angle: 90, period: 22, marks: [(b, 0, 1.5)])
            repeating(ctx, rect, angle: 0, period: 22, marks: [(a, 0, 1.5)])

        case "crosshatch":
            fillGround(ctx, rect, colors)
            let figs = figures(colors)
            let a = col(figs[0])
            let b = col(figs.count > 1 ? figs[1] : figs[0])
            repeating(ctx, rect, angle: -45, period: 14, marks: [(b, 0, 1.5)])
            repeating(ctx, rect, angle: 45, period: 14, marks: [(a, 0, 1.5)])

        case "chevron":
            fillGround(ctx, rect, colors)
            let figs = figures(colors)
            let f0 = col(figs[0])
            let f1 = col(figs[1 % figs.count])
            var p0 = Path()
            var p1 = Path()
            var ty: CGFloat = 0
            while ty < rect.height {
                var tx: CGFloat = 0
                while tx < rect.width {
                    p1.addLines([pt(tx, ty + 20), pt(tx, ty + 40), pt(tx + 20, ty + 40)])
                    p1.closeSubpath()
                    p0.addLines([pt(tx + 40, ty + 20), pt(tx + 40, ty + 40), pt(tx + 20, ty + 40)])
                    p0.closeSubpath()
                    p1.addLines([pt(tx, ty), pt(tx + 20, ty), pt(tx + 20, ty + 20)])
                    p1.closeSubpath()
                    p0.addLines([pt(tx + 20, ty), pt(tx + 40, ty), pt(tx + 20, ty + 20)])
                    p0.closeSubpath()
                    tx += 40
                }
                ty += 40
            }
            ctx.fill(p1, with: .color(f1))
            ctx.fill(p0, with: .color(f0))

        case "scales":
            fillGround(ctx, rect, colors)
            let figs = figures(colors)
            let a = col(figs[0])
            let b = col(figs.count > 1 ? figs[1] : figs[0])
            ctx.fill(scalesPath(rect, offsetX: 20, offsetY: 10), with: .color(b))
            ctx.fill(scalesPath(rect, offsetX: 0, offsetY: 0), with: .color(a))

        default: // "solid"
            fillGround(ctx, rect, colors)
        }
    }

    // ---- colour lists ------------------------------------------------------

    private static func col(_ hex: String) -> Color { Color(hex: hex) }

    private static func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    // Gradients need at least two stops — a single colour gets a partner.
    private static func ramp(_ list: [String]) -> [String] {
        list.count > 1 ? list : [list[0], Hex.contrastPartner(list[0])]
    }

    // Figure-on-ground: the first colour is the ground, the rest the marks.
    private static func figures(_ list: [String]) -> [String] {
        list.count > 1 ? Array(list.dropFirst()) : [Hex.contrastPartner(list[0])]
    }

    private static func fillGround(_ ctx: GraphicsContext, _ rect: CGRect, _ colors: [String]) {
        ctx.fill(Path(rect), with: .color(col(colors[0])))
    }

    // ---- geometry ------------------------------------------------------------

    private static func farthestCorner(_ c: CGPoint, _ rect: CGRect) -> CGFloat {
        let xs = [rect.minX, rect.maxX]
        let ys = [rect.minY, rect.maxY]
        var best: CGFloat = 0
        for x in xs {
            for y in ys {
                best = max(best, hypot(x - c.x, y - c.y))
            }
        }
        return best
    }

    // Start/end points of a CSS `linear-gradient(<angle>deg, …)` line.
    private static func cssLine(_ angle: Double, _ rect: CGRect) -> (CGPoint, CGPoint, CGFloat) {
        let a = angle * .pi / 180
        let dx = CGFloat(sin(a))
        let dy = CGFloat(-cos(a))
        let length = abs(rect.width * CGFloat(sin(a))) + abs(rect.height * CGFloat(cos(a)))
        let start = CGPoint(x: rect.midX - dx * length / 2, y: rect.midY - dy * length / 2)
        let end = CGPoint(x: rect.midX + dx * length / 2, y: rect.midY + dy * length / 2)
        return (start, end, length)
    }

    private static func fillLinear(_ ctx: GraphicsContext, _ rect: CGRect, angle: Double, _ list: [String]) {
        let (start, end, _) = cssLine(angle, rect)
        ctx.fill(Path(rect), with: .linearGradient(
            Gradient(colors: list.map(col)), startPoint: start, endPoint: end))
    }

    // A CSS repeating-linear-gradient with hard stops: `marks` are
    // (colour, from, to) offsets inside one `period`, measured along the
    // gradient line. Anything not covered by a mark stays see-through.
    private static func repeating(_ ctx: GraphicsContext, _ rect: CGRect, angle: Double,
                                  period: CGFloat, marks: [(Color, CGFloat, CGFloat)]) {
        guard period > 0, !marks.isEmpty else { return }
        let (start, end, length) = cssLine(angle, rect)
        let diag = hypot(rect.width, rect.height)
        var c = ctx
        c.translateBy(x: start.x, y: start.y)
        c.rotate(by: .radians(Double(atan2(end.y - start.y, end.x - start.x))))
        var paths = Array(repeating: Path(), count: marks.count)
        let count = Int(ceil(length / period)) + 1
        for k in 0..<count {
            let base = CGFloat(k) * period
            for (i, mark) in marks.enumerated() {
                paths[i].addRect(CGRect(x: base + mark.1, y: -diag, width: mark.2 - mark.1, height: diag * 2))
            }
        }
        for (i, mark) in marks.enumerated() {
            c.fill(paths[i], with: .color(mark.0))
        }
    }

    // Full-coverage bands: the first colour underneath (no seams), the rest
    // drawn on top in turn.
    private static func bands(_ ctx: GraphicsContext, _ rect: CGRect, angle: Double, _ list: [String], band: CGFloat) {
        ctx.fill(Path(rect), with: .color(col(list[0])))
        let marks = list.enumerated().dropFirst().map { i, hex in
            (col(hex), CGFloat(i) * band, CGFloat(i + 1) * band)
        }
        repeating(ctx, rect, angle: angle, period: band * CGFloat(list.count), marks: marks)
    }

    private static func checker(_ ctx: GraphicsContext, _ rect: CGRect, _ list: [String]) {
        let tile: CGFloat = 44
        let half = tile / 2
        if list.count >= 3 {
            // 3+ colours turn the tile into a pinwheel quilt.
            let quad = Array(list.prefix(4))
            let n = quad.count
            var ty: CGFloat = 0
            while ty < rect.height {
                var tx: CGFloat = 0
                while tx < rect.width {
                    var t = ctx
                    t.clip(to: Path(CGRect(x: tx, y: ty, width: tile, height: tile)))
                    let center = CGPoint(x: tx + half, y: ty + half)
                    for i in 0..<n {
                        let from = -90 + 360 * Double(i) / Double(n)
                        let to = -90 + 360 * Double(i + 1) / Double(n)
                        t.fill(wedge(center, radius: tile, from: from, to: to), with: .color(col(quad[i])))
                    }
                    tx += tile
                }
                ty += tile
            }
            return
        }
        // Two colours: top-right and bottom-left in the first, the other two
        // quarters in the second.
        ctx.fill(Path(rect), with: .color(col(list[0])))
        var second = Path()
        var ty: CGFloat = 0
        while ty < rect.height {
            var tx: CGFloat = 0
            while tx < rect.width {
                second.addRect(CGRect(x: tx + half, y: ty + half, width: half, height: half))
                second.addRect(CGRect(x: tx, y: ty, width: half, height: half))
                tx += tile
            }
            ty += tile
        }
        ctx.fill(second, with: .color(col(list[1])))
    }

    private static func wedge(_ c: CGPoint, radius: CGFloat, from: Double, to: Double) -> Path {
        var p = Path()
        p.move(to: c)
        let steps = 16
        for s in 0...steps {
            let a = (from + (to - from) * Double(s) / Double(steps)) * .pi / 180
            p.addLine(to: CGPoint(x: c.x + radius * CGFloat(cos(a)), y: c.y + radius * CGFloat(sin(a))))
        }
        p.closeSubpath()
        return p
    }

    // Upper half-discs sitting on the bottom edge of 40×20 tiles.
    private static func scalesPath(_ rect: CGRect, offsetX: CGFloat, offsetY: CGFloat) -> Path {
        let r: CGFloat = 0.42 * hypot(20, 20)
        var path = Path()
        var ty = offsetY - 20
        while ty < rect.height {
            var tx = offsetX - 40
            while tx < rect.width {
                let c = CGPoint(x: tx + 20, y: ty + 20)
                path.move(to: CGPoint(x: c.x - r, y: c.y))
                for s in 0...16 {
                    let a = Double.pi + Double.pi * Double(s) / 16
                    path.addLine(to: CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a))))
                }
                path.closeSubpath()
                tx += 40
            }
            ty += 20
        }
        return path
    }

    // ---- grain -----------------------------------------------------------------

    private static func grainy(_ ctx: GraphicsContext, _ rect: CGRect, _ colors: [String],
                               frequency: Double, octaves: Int, opacity: Double, tile: Int,
                               blend: GraphicsContext.BlendMode, angle: Double = 160) {
        fillGround(ctx, rect, colors)
        fillLinear(ctx, rect, angle: angle, ramp(colors))
        guard let image = NoiseTexture.image(frequency: frequency, octaves: octaves, opacity: opacity, size: tile) else {
            return
        }
        var c = ctx
        c.blendMode = blend
        c.fill(Path(rect), with: .tiledImage(image, origin: .zero,
                                             sourceRect: CGRect(x: 0, y: 0, width: 1, height: 1), scale: 1))
    }
}

// ==========================================================================
// Tiling fractal noise — stands in for the web build's SVG feTurbulence
// tile. Generated once per pattern and cached. High frequencies (the fine
// grain and static) are effectively per-pixel noise, so those skip the
// gradient-noise maths entirely.
// ==========================================================================

enum NoiseTexture {
    private static var cache: [String: Image] = [:]

    static func image(frequency: Double, octaves: Int, opacity: Double, size: Int) -> Image? {
        let key = "\(frequency)-\(octaves)-\(opacity)-\(size)"
        if let hit = cache[key] { return hit }
        guard let cg = make(frequency: frequency, octaves: octaves, opacity: opacity, size: size) else { return nil }
        let image = Image(decorative: cg, scale: 1)
        cache[key] = image
        return image
    }

    private static let gradients: [(Double, Double)] = (0..<256).map { i in
        let a = Double(i) / 256 * 2 * Double.pi
        return (cos(a), sin(a))
    }

    @inline(__always)
    private static func hash(_ x: Int, _ y: Int, _ seed: Int) -> Int {
        var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 1_274_126_177)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Int(h)
    }

    @inline(__always)
    private static func fade(_ t: Double) -> Double {
        t * t * t * (t * (t * 6 - 15) + 10)
    }

    // Gradient noise on a lattice that wraps every `period` cells, so the
    // finished tile repeats without a seam.
    private static func perlin(_ x: Double, _ y: Double, period: Int, seed: Int) -> Double {
        let x0 = Int(floor(x))
        let y0 = Int(floor(y))
        let fx = x - Double(x0)
        let fy = y - Double(y0)

        func corner(_ ix: Int, _ iy: Int, _ dx: Double, _ dy: Double) -> Double {
            let wx = ((ix % period) + period) % period
            let wy = ((iy % period) + period) % period
            let g = gradients[hash(wx, wy, seed) & 255]
            return g.0 * dx + g.1 * dy
        }

        let n00 = corner(x0, y0, fx, fy)
        let n10 = corner(x0 + 1, y0, fx - 1, fy)
        let n01 = corner(x0, y0 + 1, fx, fy - 1)
        let n11 = corner(x0 + 1, y0 + 1, fx - 1, fy - 1)
        let u = fade(fx)
        let v = fade(fy)
        let top = n00 + (n10 - n00) * u
        let bottom = n01 + (n11 - n01) * u
        return top + (bottom - top) * v
    }

    private static func sample(_ x: Int, _ y: Int, channel: Int, frequency: Double,
                               octaves: Int, size: Int) -> Double {
        let seed = 7 + channel * 101
        if frequency >= 0.5 {
            let r = Double(hash(x, y, seed) & 0xFFFF) / 65535
            return 0.5 + (r - 0.5) * 0.9
        }
        let basePeriod = max(1, Int((Double(size) * frequency).rounded()))
        var sum = 0.0
        var norm = 0.0
        var amp = 1.0
        var period = basePeriod
        for o in 0..<max(1, octaves) {
            let scale = Double(period) / Double(size)
            sum += amp * perlin(Double(x) * scale, Double(y) * scale, period: period, seed: seed + o * 13)
            norm += amp
            amp *= 0.5
            period *= 2
        }
        return max(0, min(1, 0.5 + (sum / norm) * 0.75))
    }

    private static func make(frequency: Double, octaves: Int, opacity: Double, size: Int) -> CGImage? {
        guard size > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let r = sample(x, y, channel: 0, frequency: frequency, octaves: octaves, size: size)
                let g = sample(x, y, channel: 1, frequency: frequency, octaves: octaves, size: size)
                let b = sample(x, y, channel: 2, frequency: frequency, octaves: octaves, size: size)
                let a = sample(x, y, channel: 3, frequency: frequency, octaves: octaves, size: size) * opacity
                let i = (y * size + x) * 4
                // Premultiplied alpha.
                bytes[i] = UInt8(max(0, min(255, (r * a * 255).rounded())))
                bytes[i + 1] = UInt8(max(0, min(255, (g * a * 255).rounded())))
                bytes[i + 2] = UInt8(max(0, min(255, (b * a * 255).rounded())))
                bytes[i + 3] = UInt8(max(0, min(255, (a * 255).rounded())))
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: size, height: size,
            bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}
