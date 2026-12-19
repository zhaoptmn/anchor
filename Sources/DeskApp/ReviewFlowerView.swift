import CoreGraphics
import SwiftUI

/// The six petal anchors and the two Bézier outlines come straight from
/// `Anchor-Review-Handoff/reference/flower.js`. The renderer is deliberately
/// native Core Graphics: no bitmap from the handoff is embedded.
enum ReviewFlowerRenderer {
    private static var cache: [String: CGImage] = [:]
    private static let cacheLimit = 96
    private static let designSize: CGFloat = 308

    @MainActor
    static func image(values: [Int?], dateOffset: Int, selectedPetal: Int,
                      dark: Bool, mini: Bool, hasNote: Bool, pixels: Int) -> CGImage? {
        let padded = values + Array(repeating: nil, count: max(0, 6 - values.count))
        let key = "\(padded.map { $0.map(String.init) ?? "n" }.joined(separator: ","))-\(dateOffset)-\(selectedPetal)-\(dark)-\(mini)-\(hasNote)-\(pixels)"
        if let cached = cache[key] { return cached }
        guard let image = render(values: padded, dateOffset: dateOffset, selectedPetal: selectedPetal,
                                 dark: dark, mini: mini, hasNote: hasNote, pixels: pixels) else { return nil }
        if cache.count >= cacheLimit { cache.removeAll(keepingCapacity: true) }
        cache[key] = image
        return image
    }

    private static func render(values: [Int?], dateOffset: Int, selectedPetal: Int,
                               dark: Bool, mini: Bool, hasNote: Bool, pixels: Int) -> CGImage? {
        let side = max(32, pixels)
        guard let context = CGContext(data: nil, width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }
        context.clear(CGRect(x: 0, y: 0, width: side, height: side))
        let scale = CGFloat(side) / designSize
        context.translateBy(x: 0, y: CGFloat(side))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: 154, y: 154)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        let bright = dark ? "#cdeaff" : "#ffffff"
        let strength = 0.95
        let good = values.map { $0 != nil }
        let active = good.contains(true)
        var rng = Seed(value: UInt32(truncatingIfNeeded: 16501 + abs(dateOffset) * 937))

        if !mini {
            halo(context, x: 0, y: 4, rx: 152, ry: 151,
                 inside: dark ? "#a9c9ff20" : "#ffffffed", edge: bright + "00")
            halo(context, x: -1, y: 143, rx: 88, ry: 10,
                 inside: dark ? "#0e102d8c" : "#7462aa1e", edge: "#7a7bc400")
        }
        for k in petalOrder where good[k] {
            context.saveGState()
            context.rotate(by: radians(metricAngles[k]))
            context.setAlpha(CGFloat((dark ? 0.42 : 0.52) * (selectedPetal < 0 || selectedPetal == k ? 1 : 0.4)))
            halo(context, x: 75, y: 0, rx: 87, ry: 75,
                 inside: palettes[k][1] + "a3", edge: palettes[k][1] + "00")
            context.restoreGState()
        }

        for layer in 0..<3 {
            for k in petalOrder {
                let star = selectedPetal == k
                let palette = palettes[k]
                let amount = (selectedPetal < 0 ? 1.0 : star ? 1.08 : 0.37) * strength
                context.saveGState()
                context.rotate(by: radians(metricAngles[k]))
                let curve = 1 + sin(Double(dateOffset) * 0.64 + Double(k) * 1.18) * 0.022
                let size = (star ? 1.056 : 1.0) * curve
                context.scaleBy(x: CGFloat(size), y: CGFloat(size))

                if !good[k] {
                    if layer == 0 {
                        context.setFillColor(color(dark ? "#b3d0ee09" : "#ffffff3f"))
                        context.setStrokeColor(color(star ? palette[1] + "cf" : (dark ? "#cfe1ff35" : "#839bbb42")))
                        context.setLineWidth(mini ? 3.1 : 1.2)
                        if !mini { context.setLineDash(phase: 0, lengths: [2.3, 4]) }
                        context.addPath(petalPath)
                        context.fillPath()
                        context.addPath(petalPath)
                        context.strokePath()
                    }
                    context.restoreGState()
                    continue
                }

                if layer == 0 {
                    context.rotate(by: -0.074)
                    context.setAlpha(CGFloat(min(1.0, (dark ? 0.79 : 0.87) * amount)))
                    fillLinear(context, path: petalPath,
                               from: CGPoint(x: 0, y: 0), to: CGPoint(x: 141, y: -10),
                               stops: [(0, palette[3] + "a2"), (0.33, palette[0] + "ed"),
                                       (0.71, palette[1] + "ed"), (0.96, palette[2] + "fa"),
                                       (1, palette[3] + "c4")])
                    context.saveGState()
                    context.addPath(petalPath)
                    context.clip()
                    halo(context, x: 47, y: 18, rx: 94, ry: 50,
                         inside: palette[4] + "9c", edge: palette[0] + "00")
                    halo(context, x: 107, y: -46, rx: 70, ry: 43,
                         inside: palette[3] + "d4", edge: palette[3] + "00")
                    context.restoreGState()
                }

                if layer == 1 {
                    context.rotate(by: 0.075)
                    context.setAlpha(CGFloat(min(1.0, amount * (mini ? 0.93 : 0.82))))
                    fillLinear(context, path: petalPath,
                               from: CGPoint(x: 22, y: -43), to: CGPoint(x: 77, y: 47),
                               stops: [(0, palette[2] + "99"), (0.16, palette[3] + "c0"),
                                       (0.38, palette[2] + "af"), (0.68, palette[1] + "c0"),
                                       (0.92, palette[0] + "a0"), (1, palette[4] + "7f")])
                    context.saveGState()
                    context.addPath(petalPath)
                    context.clip()
                    halo(context, x: 39, y: -8, rx: 84, ry: 44,
                         inside: palette[0] + "dd", edge: palette[0] + "00")
                    halo(context, x: 112, y: -35, rx: 59, ry: 61,
                         inside: palette[3] + "aa", edge: palette[3] + "00")
                    if !mini {
                        for j in 0..<68 {
                            let u = (Double(j) + 0.3) / 68
                            let endY = (u - 0.55) * 128
                            let path = CGMutablePath()
                            path.move(to: CGPoint(x: 4, y: 0))
                            path.addCurve(to: CGPoint(x: 154 - u * 14, y: endY * 1.05 + 21),
                                          control1: CGPoint(x: 42, y: (u - 0.47) * 29),
                                          control2: CGPoint(x: 85, y: (u - 0.58) * 134))
                            context.addPath(path)
                            context.setStrokeColor(color(j % 5 == 0 ? bright + "38"
                                                         : (j % 3 == 0 ? palette[4] + "18" : bright + "21")))
                            context.setLineWidth(CGFloat(0.34 + rng.next() * 0.54))
                            context.strokePath()
                        }
                        for _ in 0..<1550 {
                            let x = 12 + rng.next() * 126
                            let y = (rng.next() - 0.55) * 112
                            let value = rng.next()
                            context.setFillColor(color(value < 0.65 ? bright + "37" : palette[4] + "23"))
                            context.fill(CGRect(x: CGFloat(x), y: CGFloat(y),
                                                width: CGFloat(0.23 + rng.next() * 0.7),
                                                height: CGFloat(0.24 + rng.next() * 0.74)))
                        }
                    }
                    context.restoreGState()
                    strokeLinear(context, path: petalPath,
                                 from: CGPoint(x: 0, y: 0), to: CGPoint(x: 108, y: -36),
                                 stops: [(0, bright + "dd"), (0.6, bright + "4a"), (1, bright + "e8")],
                                 lineWidth: mini ? 1.8 : 1.1)
                }

                if layer == 2 {
                    context.setAlpha(CGFloat(min(1.0, amount * 0.88)))
                    context.rotate(by: 0.034)
                    context.scaleBy(x: 0.97, y: 0.95)
                    fillLinear(context, path: foldPath,
                               from: CGPoint(x: 20, y: -11), to: CGPoint(x: 104, y: 22),
                               stops: [(0, palette[3] + "cd"), (0.28, palette[1] + "36"),
                                       (0.69, palette[2] + "65"), (1, bright + "91")])
                    strokeLinear(context, path: foldPath,
                                 from: CGPoint(x: 12, y: 6), to: CGPoint(x: 127, y: 8),
                                 stops: [(0, bright + "be"), (0.35, bright + "48"),
                                         (0.86, bright + "a4"), (1, bright + "12")], lineWidth: 0.95)
                    if !mini {
                        let fold = CGMutablePath()
                        fold.move(to: CGPoint(x: 5, y: 1))
                        fold.addCurve(to: CGPoint(x: 126, y: 11),
                                      control1: CGPoint(x: 52, y: 1), control2: CGPoint(x: 80, y: 64))
                        fold.addCurve(to: CGPoint(x: 5, y: 1),
                                      control1: CGPoint(x: 92, y: 79), control2: CGPoint(x: 31, y: 33))
                        fillLinear(context, path: fold,
                                   from: CGPoint(x: 28, y: 5), to: CGPoint(x: 112, y: 21),
                                   stops: [(0, palette[2] + "65"), (0.67, palette[3] + "85"),
                                           (1, bright + "20")])
                        let upper = CGMutablePath()
                        upper.move(to: CGPoint(x: 9, y: -4))
                        upper.addCurve(to: CGPoint(x: 131, y: -28),
                                       control1: CGPoint(x: 58, y: -69), control2: CGPoint(x: 114, y: -76))
                        strokeLinear(context, path: upper,
                                     from: CGPoint(x: 15, y: 0), to: CGPoint(x: 117, y: -30),
                                     stops: [(0, bright + "10"), (0.62, bright + "ac"),
                                             (0.96, bright + "13")], lineWidth: 1.7)
                        let middle = CGMutablePath()
                        middle.move(to: CGPoint(x: 15, y: -4))
                        middle.addCurve(to: CGPoint(x: 126, y: -21),
                                        control1: CGPoint(x: 56, y: 6), control2: CGPoint(x: 85, y: -35))
                        strokeLinear(context, path: middle,
                                     from: CGPoint(x: 15, y: 0), to: CGPoint(x: 117, y: -30),
                                     stops: [(0, bright + "10"), (0.62, bright + "ac"),
                                             (0.96, bright + "13")], lineWidth: 1.2)
                        for _ in 0..<28 {
                            let px = rng.next() * 97 + 12
                            let py = (rng.next() - 0.5) * min(73, px * 0.72)
                            pearl(context, x: CGFloat(px), y: CGFloat(py),
                                  radius: CGFloat(0.34 + rng.next() * 0.83),
                                  fill: bright + (rng.next() > 0.5 ? "6f" : "9e"))
                        }
                        if star {
                            halo(context, x: 92, y: -8, rx: 51, ry: 48,
                                 inside: bright + "5f", edge: bright + "00")
                            speck(context, x: 97, y: -26, radius: 8, fill: bright)
                        }
                    }
                }
                context.restoreGState()
            }
        }

        context.saveGState()
        if active {
            halo(context, x: 0, y: 0, rx: 66, ry: 66, inside: bright + "fa", edge: bright + "00")
            if !mini {
                for j in 0..<48 {
                    let a = 2 * Double.pi * Double(j) / 48
                    let radius = 13 + rng.next() * 20
                    let u = cos(a), v = sin(a)
                    context.move(to: .zero)
                    context.addLine(to: CGPoint(x: u * radius, y: v * radius))
                    context.setStrokeColor(color(bright + "73"))
                    context.setLineWidth(0.7)
                    context.strokePath()
                    pearl(context, x: CGFloat(u * radius), y: CGFloat(v * radius),
                          radius: CGFloat(0.55 + rng.next() * 0.82), fill: bright + "c7")
                }
            }
            halo(context, x: 0, y: 0, rx: 25, ry: 25, inside: "#fffbdcfc", edge: "#ffefb400")
            pearlGradient(context, x: 0, y: 0, radius: mini ? 16 : 12)
        } else {
            pearl(context, x: 0, y: 0, radius: 8, fill: dark ? "#d1d5ff48" : "#afc6da72")
        }
        if !mini && active {
            for i in 0..<42 {
                let a = rng.next() * 2 * Double.pi
                let radius = 92 + rng.next() * 88
                let u = cos(a) * radius, v = sin(a) * radius
                if abs(u) > 149 || abs(v) > 145 { continue }
                if i % 6 == 0 {
                    speck(context, x: CGFloat(u), y: CGFloat(v),
                          radius: CGFloat(2 + rng.next() * 4), fill: bright + "ee")
                } else {
                    pearl(context, x: CGFloat(u), y: CGFloat(v),
                          radius: CGFloat(0.35 + rng.next() * 1.4), fill: bright + "dd")
                }
            }
            if hasNote {
                speck(context, x: 0, y: 0, radius: 10, fill: "#e59d32")
                speck(context, x: 0, y: 0, radius: 5, fill: "#fffde0")
            }
        }
        context.restoreGState()
        return context.makeImage()
    }

    private static let petalOrder = [0, 1, 5, 3, 2, 4]
    private static let metricAngles: [Double] = [-90, -30, 150, 90, 210, 30]
    private static let palettes: [[String]] = [
        ["#376aff", "#578eff", "#94d9ff", "#d4f3ff", "#3c55dd"],
        ["#7350f2", "#9c79ff", "#cbb3ff", "#f6d8ff", "#6453da"],
        ["#07aa8f", "#2bc295", "#9de9b2", "#dfffc2", "#058796"],
        ["#ff9736", "#ffb44d", "#ffdc78", "#fff5a1", "#ee7054"],
        ["#009dda", "#17bcee", "#7eeafa", "#c5fffb", "#2d72dc"],
        ["#f35a91", "#ff7a99", "#ffacc0", "#ffdfcd", "#d64091"]
    ]

    private static let petalPath: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -3, y: 0))
        path.addCurve(to: CGPoint(x: 87, y: -60),
                      control1: CGPoint(x: 17, y: -25), control2: CGPoint(x: 45, y: -63))
        path.addCurve(to: CGPoint(x: 137, y: -10),
                      control1: CGPoint(x: 119, y: -58), control2: CGPoint(x: 137, y: -35))
        path.addCurve(to: CGPoint(x: 86, y: 49),
                      control1: CGPoint(x: 138, y: 19), control2: CGPoint(x: 117, y: 46))
        path.addCurve(to: CGPoint(x: -3, y: 0),
                      control1: CGPoint(x: 48, y: 53), control2: CGPoint(x: 20, y: 23))
        path.closeSubpath()
        return path
    }()

    private static let foldPath: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addCurve(to: CGPoint(x: 116, y: -43),
                      control1: CGPoint(x: 29, y: -5), control2: CGPoint(x: 61, y: -50))
        path.addCurve(to: CGPoint(x: 134, y: -12),
                      control1: CGPoint(x: 128, y: -41), control2: CGPoint(x: 134, y: -27))
        path.addCurve(to: CGPoint(x: 0, y: 0),
                      control1: CGPoint(x: 132, y: 22), control2: CGPoint(x: 87, y: 52))
        path.closeSubpath()
        return path
    }()

    private static func radians(_ degrees: Double) -> CGFloat {
        CGFloat(degrees * .pi / 180)
    }

    static func color(_ hex: String) -> CGColor {
        var text = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if text.count == 6 { text += "ff" }
        guard text.count == 8, let value = UInt32(text, radix: 16) else {
            return CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        }
        let r = CGFloat((value >> 24) & 0xff) / 255
        let g = CGFloat((value >> 16) & 0xff) / 255
        let b = CGFloat((value >> 8) & 0xff) / 255
        let a = CGFloat(value & 0xff) / 255
        return CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(),
                       components: [r, g, b, a]) ?? CGColor(red: r, green: g, blue: b, alpha: a)
    }

    private static func gradient(_ stops: [(Double, String)]) -> CGGradient? {
        let colors = stops.map { color($0.1) } as CFArray
        let locations = stops.map { CGFloat($0.0) }
        return CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                          locations: locations)
    }

    private static func fillLinear(_ context: CGContext, path: CGPath,
                                   from: CGPoint, to: CGPoint, stops: [(Double, String)]) {
        guard let gradient = gradient(stops) else { return }
        context.saveGState()
        context.addPath(path)
        context.clip()
        context.drawLinearGradient(gradient, start: from, end: to, options: [])
        context.restoreGState()
    }

    private static func strokeLinear(_ context: CGContext, path: CGPath,
                                     from: CGPoint, to: CGPoint,
                                     stops: [(Double, String)], lineWidth: CGFloat) {
        guard let gradient = gradient(stops) else { return }
        context.saveGState()
        context.addPath(path)
        context.setLineWidth(lineWidth)
        context.replacePathWithStrokedPath()
        context.clip()
        context.drawLinearGradient(gradient, start: from, end: to, options: [])
        context.restoreGState()
    }

    private static func halo(_ context: CGContext, x: Double, y: Double,
                             rx: Double, ry: Double, inside: String, edge: String) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: [color(inside), color(edge)] as CFArray,
                                        locations: [0, 1]) else { return }
        context.saveGState()
        context.translateBy(x: CGFloat(x), y: CGFloat(y))
        context.scaleBy(x: CGFloat(rx), y: CGFloat(ry))
        context.drawRadialGradient(gradient, startCenter: CGPoint(x: 0, y: 0), startRadius: 0.01,
                                   endCenter: .zero, endRadius: 1, options: [.drawsAfterEndLocation])
        context.restoreGState()
    }

    private static func pearl(_ context: CGContext, x: Double, y: Double,
                              radius: Double, fill: String) {
        context.setFillColor(color(fill))
        context.fillEllipse(in: CGRect(x: x - radius, y: y - radius,
                                       width: radius * 2, height: radius * 2))
    }

    private static func pearlGradient(_ context: CGContext, x: Double, y: Double, radius: Double) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: [color("#ffffff"), color("#fff9d8"),
                                                 color("#ffdf9c"), color("#fff9e9")] as CFArray,
                                        locations: [0, 0.65, 0.89, 1]) else { return }
        context.saveGState()
        context.addEllipse(in: CGRect(x: x - radius, y: y - radius,
                                      width: radius * 2, height: radius * 2))
        context.clip()
        context.drawRadialGradient(gradient,
                                   startCenter: CGPoint(x: x - 4, y: y - 5), startRadius: 0.1,
                                   endCenter: CGPoint(x: x, y: y), endRadius: radius * 1.02,
                                   options: [.drawsAfterEndLocation])
        context.restoreGState()
    }

    private static func speck(_ context: CGContext, x: Double, y: Double,
                              radius: Double, fill: String) {
        context.saveGState()
        context.translateBy(x: CGFloat(x), y: CGFloat(y))
        context.scaleBy(x: 0.8 * CGFloat(radius), y: CGFloat(radius))
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: -1))
        path.addQuadCurve(to: CGPoint(x: 1, y: 0), control: CGPoint(x: 0.1, y: -0.08))
        path.addQuadCurve(to: CGPoint(x: 0, y: 1), control: CGPoint(x: 0.1, y: 0.08))
        path.addQuadCurve(to: CGPoint(x: -1, y: 0), control: CGPoint(x: -0.1, y: 0.08))
        path.addQuadCurve(to: CGPoint(x: 0, y: -1), control: CGPoint(x: -0.1, y: -0.08))
        context.addPath(path)
        context.setFillColor(color(fill))
        context.fillPath()
        context.restoreGState()
    }

    private struct Seed {
        var value: UInt32
        mutating func next() -> Double {
            value = 1664525 &* value &+ 1013904223
            return Double(value) / 4294967296
        }
    }
}

struct ReviewFlower: View {
    let values: [Int?]
    let dateOffset: Int
    var selectedPetal: Int = -1
    var hasNote: Bool = false
    var mini: Bool = false
    var pixels: Int = 710

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if let image = ReviewFlowerRenderer.image(values: values, dateOffset: dateOffset,
                                                      selectedPetal: selectedPetal,
                                                      dark: scheme == .dark, mini: mini,
                                                      hasNote: hasNote, pixels: pixels) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
            } else {
                Color.clear
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
