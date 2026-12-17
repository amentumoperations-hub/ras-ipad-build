import SwiftUI

// ==========================================================================
// Connect Phase — wireframe globe (GlobeCanvas).
//
// A tilted 3D globe: dotted landmass, fresnel rim and atmosphere glow, and a
// latitude scan band sweeping north/south. The monitoring stations come
// online one link at a time — each link draws itself across the globe, then
// carries a glowing packet with a comet tail. A satellite circles on its own
// orbit and HUD rings turn round the outside. Everything is sized from the
// canvas width.
// ==========================================================================

private struct City {
    let name: String
    let lat: Double
    let lon: Double
}

private let cities: [City] = [
    City(name: "New York", lat: 40.7, lon: -74.0),
    City(name: "London", lat: 51.5, lon: -0.1),
    City(name: "Tokyo", lat: 35.7, lon: 139.7),
    City(name: "Delhi", lat: 28.6, lon: 77.2),
    City(name: "Cape Town", lat: -33.9, lon: 18.4),
    City(name: "Singapore", lat: 1.3, lon: 103.8),
    City(name: "Sao Paulo", lat: -23.5, lon: -46.6),
    City(name: "Sydney", lat: -33.9, lon: 151.2),
]

private let arcs: [(Int, Int)] = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 0), (1, 7)]

private let globeSpin = 18 * D2R      // rad/sec
private let globeTilt = 0.38          // rad the north pole leans toward the viewer
private let linkFirst = 2.0           // s before the first link comes up
private let linkGap = 3.5             // s between links
private let linkDraw = 1.2            // s for a link to draw itself across
private let packetPeriod = 2.4        // s for a packet to cross a link
private let arcSegments = 48

private typealias Vec3 = (x: Double, y: Double, z: Double)

// Globe-local unit vector for a lat/lon (y points down the screen).
private func toVec(_ latDeg: Double, _ lonDeg: Double) -> Vec3 {
    let lat = latDeg * D2R
    let lon = lonDeg * D2R
    return (cos(lat) * sin(lon), -sin(lat), cos(lat) * cos(lon))
}

// Pseudo-continents: low-frequency waves summed and thresholded, so the
// dots clump into land-like blobs.
private func landNoise(_ lat: Double, _ lon: Double) -> Double {
    sin(lat * 2.1 + 0.6) * cos(lon * 1.3 - 0.4)
        + 0.6 * sin(lat * 3.7 - lon * 2.2 + 1.3)
        + 0.45 * cos(lat * 5.3 + lon * 3.1)
}

// Fibonacci-sphere dots, kept only where the noise says "land".
private let landDots: [(v: Vec3, lat: Double)] = {
    var pts: [(v: Vec3, lat: Double)] = []
    let n = 2400
    let golden = Double.pi * (3 - sqrt(5))
    for i in 0..<n {
        let sy = 1 - (Double(i) / Double(n - 1)) * 2
        let lat = asin(sy)
        let lon = (Double(i) * golden).truncatingRemainder(dividingBy: TAU)
        if landNoise(lat, lon) > 0.1 {
            pts.append((v: (cos(lat) * sin(lon), -sy, cos(lat) * cos(lon)), lat: lat))
        }
    }
    return pts
}()

// Each link as a great-circle path lifted off the surface (higher for
// longer hops), precomputed once in globe-local space.
private let arcPaths: [[Vec3]] = arcs.map { pair in
    let va = toVec(cities[pair.0].lat, cities[pair.0].lon)
    let vb = toVec(cities[pair.1].lat, cities[pair.1].lon)
    let dot = clamp(va.x * vb.x + va.y * vb.y + va.z * vb.z, -1, 1)
    let omega = acos(dot)
    let lift = 0.08 + 0.26 * (omega / Double.pi)
    var pts: [Vec3] = []
    for i in 0...arcSegments {
        let t = Double(i) / Double(arcSegments)
        let s = sin(omega) == 0 ? 1 : sin(omega)
        let ka = sin((1 - t) * omega) / s
        let kb = sin(t * omega) / s
        let alt = 1 + lift * sin(Double.pi * t)
        pts.append(((va.x * ka + vb.x * kb) * alt, (va.y * ka + vb.y * kb) * alt, (va.z * ka + vb.z * kb) * alt))
    }
    return pts
}

// How many links are up `elapsed` seconds after the phase began.
private func linksOnline(_ elapsed: Double) -> Int {
    if elapsed < linkFirst { return 0 }
    return min(arcs.count, Int(floor((elapsed - linkFirst) / linkGap)) + 1)
}

struct GlobeCanvas: View {
    let startedAt: Double

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let t = simTime(timeline.date)
                GlobeCanvas.draw(&ctx, S: Double(size.width), t: t, elapsed: t - startedAt)
            }
        }
    }

    private struct Projected {
        let x: Double
        let y: Double
        let hidden: Bool
    }

    static func draw(_ ctx: inout GraphicsContext, S: Double, t: Double, elapsed: Double) {
        guard S > 0 else { return }
        let green = RGB.green
        let cyan = RGB.cyan
        let k = max(0.7, S / 460)
        let cx = S / 2
        let cy = S / 2
        let R = S * 0.3

        // --- view transform: spin about the axis, then tilt toward the viewer ---
        let rot = t * globeSpin
        let cosR = cos(rot), sinR = sin(rot)
        let cosT = cos(globeTilt), sinT = sin(globeTilt)
        func view(_ x: Double, _ y: Double, _ z: Double, spin: Bool = true) -> Vec3 {
            let xr = spin ? x * cosR + z * sinR : x
            let zr = spin ? z * cosR - x * sinR : z
            return (xr, y * cosT + zr * sinT, -y * sinT + zr * cosT)
        }
        // Behind the globe's disc (lifted arcs/orbits can peek over the limb).
        func hidden(_ v: Vec3) -> Bool { v.z < 0 && v.x * v.x + v.y * v.y < 1 }

        ctx.blendMode = .normal

        // --- atmosphere halo ---
        ctx.fill(circle(cx, cy, R * 1.34), with: .radialGradient(
            Gradient(stops: [
                .init(color: green.color(0.24), location: 0),
                .init(color: green.color(0.08), location: 0.35),
                .init(color: green.color(0), location: 1),
            ]),
            center: CGPoint(cx, cy), startRadius: CGFloat(R * 0.92), endRadius: CGFloat(R * 1.34)))

        // --- sphere body, lit from the upper left, with a fresnel rim ---
        let disc = circle(cx, cy, R)
        ctx.fill(disc, with: .radialGradient(
            Gradient(stops: [
                .init(color: Color(hex: "1E3A55"), location: 0),
                .init(color: Color(hex: "0D1C30"), location: 0.6),
                .init(color: Color(hex: "060D19"), location: 1),
            ]),
            center: CGPoint(cx - R * 0.35, cy - R * 0.4), startRadius: CGFloat(R * 0.1), endRadius: CGFloat(R * 1.3)))
        ctx.fill(disc, with: .radialGradient(
            Gradient(colors: [green.color(0), green.color(0.3)]),
            center: CGPoint(cx, cy), startRadius: CGFloat(R * 0.78), endRadius: CGFloat(R)))

        // --- graticule: back half faint, front half brighter ---
        var back = Path()
        var front = Path()
        func addLine(_ steps: Int, _ sample: (Double) -> Vec3) {
            var px = 0.0, py = 0.0, pz = 0.0
            for i in 0...steps {
                let v = sample(Double(i) / Double(steps))
                let sx = cx + v.x * R
                let sy = cy + v.y * R
                if i > 0 {
                    if pz + v.z > 0 {
                        front.move(to: CGPoint(px, py))
                        front.addLine(to: CGPoint(sx, sy))
                    } else {
                        back.move(to: CGPoint(px, py))
                        back.addLine(to: CGPoint(sx, sy))
                    }
                }
                px = sx
                py = sy
                pz = v.z
            }
        }
        for latDeg in stride(from: -60.0, through: 60.0, by: 30.0) {
            let lat = latDeg * D2R
            addLine(72) { u in view(cos(lat) * sin(u * TAU), -sin(lat), cos(lat) * cos(u * TAU)) }
        }
        for lonDeg in stride(from: 0.0, to: 180.0, by: 30.0) {
            let lon = lonDeg * D2R
            addLine(72) { u in
                let a = u * TAU
                return view(cos(a) * sin(lon), sin(a), cos(a) * cos(lon))
            }
        }
        ctx.stroke(back, with: .color(green.color(0.05)), lineWidth: 1)
        ctx.stroke(front, with: .color(green.color(0.2)), lineWidth: 1)

        // --- scan band sweeping north <-> south ---
        let scanLat = sin(t * 0.5) * 65 * D2R
        var scan = Path()
        var prevScan: (x: Double, y: Double, front: Bool)?
        for i in 0...96 {
            let a = Double(i) / 96 * TAU
            let v = view(cos(scanLat) * sin(a), -sin(scanLat), cos(scanLat) * cos(a))
            let p = (x: cx + v.x * R, y: cy + v.y * R, front: v.z > 0)
            if let sp = prevScan, sp.front && p.front {
                scan.move(to: CGPoint(sp.x, sp.y))
                scan.addLine(to: CGPoint(p.x, p.y))
            }
            prevScan = p
        }
        ctx.blendMode = .plusLighter
        ctx.stroke(scan, with: .color(cyan.color(0.1)), lineWidth: CGFloat(6 * k))
        ctx.stroke(scan, with: .color(cyan.color(0.55)), lineWidth: 1.2)

        // --- dotted landmass (dots in the scan band light up) ---
        // Bucketed by brightness so it is a handful of fills, not a thousand.
        let dot = 1.9 * k
        let levels = 8
        var buckets = Array(repeating: Path(), count: levels)
        var band = Path()
        for p in landDots {
            let v = view(p.v.x, p.v.y, p.v.z)
            if v.z <= 0.02 { continue }
            let d = dot * (0.7 + 0.5 * v.z)
            let rect = CGRect(x: cx + v.x * R - d / 2, y: cy + v.y * R - d / 2, width: d, height: d)
            if abs(p.lat - scanLat) < 0.07 {
                band.addRect(rect)
            } else {
                let level = min(levels - 1, Int(v.z * Double(levels)))
                buckets[level].addRect(rect)
            }
        }
        for (i, path) in buckets.enumerated() {
            let z = (Double(i) + 0.5) / Double(levels)
            ctx.fill(path, with: .color(green.color(0.22 + 0.6 * z)))
        }
        ctx.fill(band, with: .color(cyan.color(0.95)))

        // --- links: come online one by one, then carry packets ---
        var online = Array(repeating: false, count: cities.count)
        for (i, path) in arcPaths.enumerated() {
            let age = elapsed - (linkFirst + Double(i) * linkGap)
            if age < 0 { continue }
            online[arcs[i].0] = true
            online[arcs[i].1] = true
            let drawn = easeOut3(min(1, age / linkDraw))
            let last = Int((drawn * Double(arcSegments)).rounded())

            let proj: [Projected] = path.map { p in
                let v = view(p.x, p.y, p.z)
                return Projected(x: cx + v.x * R, y: cy + v.y * R, hidden: hidden(v))
            }
            var line = Path()
            if last >= 1 {
                for j in 1...last where !proj[j - 1].hidden && !proj[j].hidden {
                    line.move(to: CGPoint(proj[j - 1].x, proj[j - 1].y))
                    line.addLine(to: CGPoint(proj[j].x, proj[j].y))
                }
            }
            ctx.stroke(line, with: .color(green.color(0.1)), style: StrokeStyle(lineWidth: CGFloat(5 * k), lineCap: .round))
            ctx.stroke(line, with: .color(green.color(0.55)), style: StrokeStyle(lineWidth: CGFloat(1.2 * k), lineCap: .round))

            if drawn < 1 {
                // Bright head while the link is still reaching out.
                let head = proj[last]
                if !head.hidden { ctx.glow(cyan, head.x, head.y, 12 * k, 0.9) }
                continue
            }

            // Packet with a comet tail.
            let u = ((age - linkDraw) / packetPeriod + Double(i) * 0.17).truncatingRemainder(dividingBy: 1)
            let idx = u * Double(arcSegments)
            let tail = 9
            for j in 1...tail {
                let i0 = Int(floor(idx - Double(j)))
                let i1 = Int(floor(idx - Double(j) + 1))
                if i0 < 0 { break }
                if proj[i0].hidden || proj[i1].hidden { continue }
                ctx.line(proj[i0].x, proj[i0].y, proj[i1].x, proj[i1].y,
                         cyan.color(0.7 * (1 - Double(j) / Double(tail))), 2 * k)
            }
            let j0 = Int(floor(idx))
            let j1 = min(arcSegments, j0 + 1)
            let f = idx - Double(j0)
            if !proj[j0].hidden && !proj[j1].hidden {
                let hx = proj[j0].x + (proj[j1].x - proj[j0].x) * f
                let hy = proj[j0].y + (proj[j1].y - proj[j0].y) * f
                ctx.glow(cyan, hx, hy, 9 * k, 1)
                ctx.fill(circle(hx, hy, 1.6 * k), with: .color(Color.white.opacity(0.95)))
            }
        }

        // --- stations: dim until a link reaches them, then beacon ---
        for (i, city) in cities.enumerated() {
            let cv = toVec(city.lat, city.lon)
            let v = view(cv.x, cv.y, cv.z)
            if v.z <= 0 { continue }
            let x = cx + v.x * R
            let y = cy + v.y * R
            let facing = clamp(v.z * 3, 0, 1)
            if !online[i] {
                ctx.fill(circle(x, y, 2 * k), with: .color(green.color(0.35 * facing)))
                continue
            }
            ctx.glow(green, x, y, 12 * k, 0.8 * facing)
            let ring = (t * 0.6 + Double(i) * 0.13).truncatingRemainder(dividingBy: 1)
            ctx.stroke(circle(x, y, (4 + ring * 14) * k), with: .color(green.color(0.6 * (1 - ring) * facing)), lineWidth: 1)
            ctx.fill(circle(x, y, 2.2 * k), with: .color(Color.white.opacity(0.95 * facing)))
            ctx.text(city.name.uppercased(), x + 8 * k, y, size: (9 * k).rounded(), color: green.color(0.8 * facing))
        }

        // --- satellite on its own inclined orbit (doesn't spin with the globe) ---
        let orbit = 1.3
        let inc = 58 * D2R
        func orbitAt(_ a: Double) -> Vec3 {
            let ox = cos(a) * orbit
            let oy = sin(a) * orbit * cos(inc)
            let oz = sin(a) * orbit * sin(inc)
            let c = cos(0.5), s = sin(0.5)
            return view(ox * c + oz * s, oy, oz * c - ox * s, spin: false)
        }
        var orbitFront = Path()
        var orbitBack = Path()
        var prev: Projected?
        for i in 0...120 {
            let v = orbitAt(Double(i) / 120 * TAU)
            let p = Projected(x: cx + v.x * R, y: cy + v.y * R, hidden: hidden(v))
            if let prev {
                if p.hidden || prev.hidden {
                    orbitBack.move(to: CGPoint(prev.x, prev.y))
                    orbitBack.addLine(to: CGPoint(p.x, p.y))
                } else {
                    orbitFront.move(to: CGPoint(prev.x, prev.y))
                    orbitFront.addLine(to: CGPoint(p.x, p.y))
                }
            }
            prev = p
        }
        let dash = StrokeStyle(lineWidth: 1, dash: [CGFloat(2 * k), CGFloat(5 * k)])
        ctx.stroke(orbitBack, with: .color(cyan.color(0.06)), style: dash)
        ctx.stroke(orbitFront, with: .color(cyan.color(0.28)), style: dash)
        for n in 0..<2 {
            let v = orbitAt(t * 0.45 + Double(n) * Double.pi)
            if hidden(v) { continue }
            let x = cx + v.x * R
            let y = cy + v.y * R
            // Faint beam down to the point below it on the surface.
            let len = sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
            let gx = cx + (v.x / len) * R
            let gy = cy + (v.y / len) * R
            if v.z > 0 {
                var beam = Path()
                beam.move(to: CGPoint(x, y))
                beam.addLine(to: CGPoint(gx, gy))
                ctx.stroke(beam, with: .linearGradient(
                    Gradient(colors: [cyan.color(0.45), cyan.color(0)]),
                    startPoint: CGPoint(x, y), endPoint: CGPoint(gx, gy)), lineWidth: 1)
            }
            ctx.glow(cyan, x, y, 10 * k, 0.9)
            ctx.fill(Path(CGRect(x: x - 2 * k, y: y - 2 * k, width: 4 * k, height: 4 * k)),
                     with: .color(Color(red: 230 / 255, green: 250 / 255, blue: 1, opacity: 0.95)))
        }

        // --- HUD rings turning round the outside ---
        ctx.blendMode = .normal
        let r1 = R * 1.4
        ctx.stroke(circle(cx, cy, r1), with: .color(green.color(0.14)), lineWidth: 1)
        var ticks = Path()
        let spin1 = t * 0.1
        for i in 0..<72 {
            let a = Double(i) / 72 * TAU + spin1
            let len = i % 6 == 0 ? 7 * k : 3 * k
            ticks.move(to: CGPoint(cx + cos(a) * r1, cy + sin(a) * r1))
            ticks.addLine(to: CGPoint(cx + cos(a) * (r1 + len), cy + sin(a) * (r1 + len)))
        }
        ctx.stroke(ticks, with: .color(green.color(0.3)), lineWidth: 1)

        let r2 = R * 1.52
        let spin2 = -t * 0.22
        for i in 0..<3 {
            let a0 = Double(i) / 3 * TAU + spin2
            ctx.stroke(arcPath(cx, cy, r2, from: a0, to: a0 + 0.8, steps: 20), with: .color(green.color(0.55)),
                       style: StrokeStyle(lineWidth: CGFloat(2 * k), lineCap: .round))
            ctx.glow(green, cx + cos(a0 + 0.8) * r2, cy + sin(a0 + 0.8) * r2, 6 * k, 0.7)
        }

        let r3 = R * 1.33
        ctx.stroke(circle(cx, cy, r3), with: .color(green.color(0.22)),
                   style: StrokeStyle(lineWidth: 1, dash: [CGFloat(2 * k), CGFloat(7 * k)],
                                      dashPhase: CGFloat(-t * 0.35 * r3)))
    }
}

// Connect Phase — globe + status text, plus a strip showing the station
// links coming online.
struct ConnectPhaseView: View {
    let stage: CGSize
    @State private var startedAt = simTime(Date())

    var body: some View {
        let size = max(200, min(460, stage.width, stage.height - 110))
        VStack(spacing: 10) {
            GlobeCanvas(startedAt: startedAt)
                .frame(width: size, height: size)

            Text("ESTABLISHING CONNECTION…")
                .font(.ras(22, .bold))
                .tracking(3)
                .foregroundStyle(Color.rasGreen)
                .neonGlow(.rasGreen)
                .multilineTextAlignment(.center)
            Text("Scanning global radiation monitoring network")
                .font(.ras(13))
                .foregroundStyle(Color.rasTextMuted)

            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let links = linksOnline(simTime(context.date) - startedAt)
                HStack(spacing: 12) {
                    HStack(spacing: 4) {
                        ForEach(0..<arcs.count, id: \.self) { i in
                            let on = i < links
                            RoundedRectangle(cornerRadius: 2)
                                .fill(on ? Color.rasGreen : Color.rasGreen.opacity(0.1))
                                .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.rasGreen.opacity(on ? 0 : 0.25), lineWidth: 1))
                                .frame(width: 22, height: 6)
                                .shadow(color: Color.rasGreen.opacity(on ? 0.6 : 0), radius: 5)
                                .animation(.easeOut(duration: 0.4), value: on)
                        }
                    }
                    Text("LINKS \(links)/\(arcs.count)")
                        .font(.rasMono(11, .bold))
                        .tracking(2)
                        .monospacedDigit()
                        .foregroundStyle(Color.rasGreen)
                }
            }
            .padding(.top, 6)
        }
        .phaseIn()
    }
}
