// FlowHourglass.swift · macOS 15+. 将此文件加入现有 SwiftUI 应用目标。
// 输入是应用原有计时器的快照，组件不创建计时任务、不读写文件。
import Foundation
import CoreGraphics
import SwiftUI

public struct FlowHourglassReading: Equatable, Sendable {
    public enum Phase: String, Sendable { case idle, running, paused, confirming }

    /// nil 表示尚未设置。0 为真实的零预算。
    public let budgetSeconds: Int?
    /// 今日已保存 + 本次属于今天的有效时长。已含活动段，不再加 sessionSeconds。
    public let usedTodaySeconds: Int
    /// 本次完整有效时长，跨午夜仍保留整段。
    public let sessionSeconds: Int
    public let phase: Phase

    public init(budgetSeconds: Int?, usedTodaySeconds: Int, sessionSeconds: Int, phase: Phase) {
        self.budgetSeconds = budgetSeconds.map { max(0, $0) }
        self.usedTodaySeconds = max(0, usedTodaySeconds)
        self.sessionSeconds = max(0, sessionSeconds)
        self.phase = phase
    }

    public var fraction: Double? {
        guard let budgetSeconds else { return nil }
        return budgetSeconds == 0 ? 1 : min(1, Double(usedTodaySeconds) / Double(budgetSeconds))
    }
    public var overtime: Bool { budgetSeconds.map { usedTodaySeconds > $0 } ?? false }
    public var needsSetup: Bool { budgetSeconds == nil && phase == .idle }
    public var caption: String {
        guard let b = budgetSeconds else { return needsSetup ? "尚未设置" : "本次计时" }
        if usedTodaySeconds == b { return "今日已用完" }
        return overtime ? "已超出预算" : "今日剩余"
    }
    public var seconds: Int { budgetSeconds.map { abs($0 - usedTodaySeconds) } ?? sessionSeconds }
    public var mainText: String { needsSetup ? "设置时间预算" : Self.format(seconds) }
    public var detailLabel: String { phase == .idle || budgetSeconds == nil ? "今日已用" : "本次已玩" }
    public var detailText: String { Self.format(phase == .idle || budgetSeconds == nil ? usedTodaySeconds : sessionSeconds) }
    public var drawsStream: Bool { phase != .idle && (fraction ?? 1) < 1 }
    public var flowing: Bool { drawsStream && phase == .running }
    public static func format(_ seconds: Int) -> String {
        let t = max(0, seconds)
        let m = String(t / 60), s = String(t % 60)
        return (m.count == 1 ? "0" : "") + m + ":" + (s.count == 1 ? "0" : "") + s
    }
}

/// 中央沙漏、说明和主数字。下方明细及按钮继续使用项目原有操作。
public struct FlowHourglass: View {
    public let reading: FlowHourglassReading
    public var visible: Bool
    private let configureBudget: () -> Void
    @Environment(\.colorScheme) private var scheme

    public init(reading: FlowHourglassReading, visible: Bool = true, configureBudget: @escaping () -> Void) {
        self.reading = reading
        self.visible = visible
        self.configureBudget = configureBudget
    }

    public var body: some View {
        GeometryReader { box in
            let w = box.size.width, h = box.size.height
            let digits = String(reading.seconds / 60).count
            let factor = digits < 3 ? 1.0 : (digits == 3 ? 0.82 : 0.68)
            let dial = min(max(71, w * 0.163), 94, h * 0.24) * factor
            let point = min(dial, max(1, w - 14) / (Double(max(2, digits)) * 1.27 + 0.32))
            let dark = scheme == .dark
            let ink = Color(cgColor: SandPaint.color(dark ? 0xecf6ff : 0x102338))
            let amber = Color(cgColor: SandPaint.color(dark ? 0xffc084 : 0xaa5e20))
            ZStack {
                FlowHourglassArt(reading: reading, visible: visible)
                Text(reading.caption)
                    .font(.system(size: min(16, max(14, w * 0.031)), weight: .medium))
                    .tracking(1.4)
                    .foregroundStyle(reading.overtime ? amber : ink)
                    .shadow(color: dark ? Color.black.opacity(0.65) : Color.white, radius: 4)
                    .offset(y: -(reading.needsSetup ? 46 : point * 0.5 + 20))
                    .accessibilityHidden(true)
                if reading.needsSetup {
                    Button("设置时间预算", action: configureBudget)
                        .font(.system(size: min(29, max(20, w * 0.047)), weight: .medium))
                        .foregroundStyle(Color.accentColor).buttonStyle(.plain)
                        .padding(.horizontal, 15).padding(.vertical, 8)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
                } else {
                    HStack(spacing: 0) {
                        Text(minutes).frame(width: halfWidth(point), alignment: .trailing)
                        VStack(spacing: point * 0.236) {
                            Circle().frame(width: point * 0.078, height: point * 0.078)
                            Circle().frame(width: point * 0.078, height: point * 0.078)
                        }.frame(width: point * 0.238)
                        Text(lastTwo).frame(width: halfWidth(point), alignment: .leading)
                    }
                    .font(.system(size: point, weight: .light)).monospacedDigit()
                    .tracking(-point * 0.045).lineLimit(1)
                    .foregroundStyle(reading.overtime ? amber : ink)
                    .shadow(color: dark ? .black.opacity(0.22) : .white.opacity(0.54), radius: 5)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(reading.caption + "，" + String(reading.seconds / 60) + " 分 " + String(reading.seconds % 60) + " 秒" + stateSuffix))
                    .allowsHitTesting(false)
                }
            }.frame(width: w, height: h)
        }
    }
    private var minutes: String { String(reading.mainText.dropLast(3)) }
    private var lastTwo: String { String(reading.mainText.suffix(2)) }
    private func halfWidth(_ p: CGFloat) -> CGFloat { p * 0.63 * CGFloat(max(2, minutes.count)) }
    private var stateSuffix: String {
        switch reading.phase {
        case .paused: return "，已暂停"
        case .confirming: return "，等待确认"
        case .running: return "，正在计时"
        case .idle: return ""
        }
    }
}

/// 仅绘制透明背景。若已有主数字，用本视图替换旧的背景，二者无需同时添加。
public struct FlowHourglassArt: View {
    public let reading: FlowHourglassReading
    public var visible: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scene
    @State private var motionStart: TimeInterval?
    @State private var still: TimeInterval?

    public init(reading: FlowHourglassReading, visible: Bool = true) {
        self.reading = reading
        self.visible = visible
    }
    private var ticking: Bool { visible && scene != .background && !reduceMotion && reading.flowing }

    public var body: some View {
        let dark = scheme == .dark
        let ratio = reading.fraction
        let stream = reading.drawsStream && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !ticking)) { _ in
            // 单调时间只用于粒子位置。时长和沙量始终来自 reading。
            let now = ProcessInfo.processInfo.systemUptime
            let phase = (still ?? Double(reading.sessionSeconds)) + (motionStart.map { max(0, now - $0) } ?? 0)
            Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                context.withCGContext { cg in
                    SandPaint.draw(in: cg, size: size, dark: dark, fraction: ratio, motion: phase, stream: stream)
                }
            }
        }
        .onChange(of: ticking, initial: true) { _, on in
            let now = ProcessInfo.processInfo.systemUptime
            if let t = motionStart { still = (still ?? 0) + max(0, now - t) }
            if still == nil { still = Double(reading.sessionSeconds) }
            motionStart = on ? now : nil
        }
        .onChange(of: reading.phase) { _, mode in
            if mode == .idle { still = 0 }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// 与离线样稿一致的旋转体体积近似。各水平切片的 π 因子可约去。
enum SandShape {
    static func radius(_ y: Double) -> Double {
        let z = abs(y), t = max(0, min(1, (z - 145) / 36))
        return 6.7 + 115.7 * (1 - exp(-pow(z / 78, 1.83))) - 17.5 * pow(t, 3.1)
    }
    static func cone(_ x: Double) -> Double { 0.39 * (sqrt(9 + x*x) - 3) }
    static func dip(_ x: Double) -> Double { 13.5 * exp(-x*x / 1350) }

    private struct Capacity {
        let top: [Double], pile: [Double], load: Double
        init() {
            var a = Array(repeating: 0.0, count: 172), b = a
            var capacity = 0.0
            for j in 0..<342 {
                let z = 0.25 + Double(j) * 0.5, r = max(2.2, radius(z) - 5.2), square = r*r
                capacity += square * 0.5
                for i in 0...171 {
                    let h = Double(i)
                    if z < h {
                        let hole = max(0, -1350 * log(min((h-z)/13.5, 1)))
                        a[i] += max(0, square - hole) * 0.5
                    }
                    let dist = z - (171 - h)
                    if dist > 0 {
                        let u = dist / 0.39 + 3
                        b[i] += min(square, max(0, u*u - 9)) * 0.5
                    }
                }
            }
            top = a; pile = b; load = min(0.668 * capacity, b[149])
        }
    }
    private static let table = Capacity()
    private static func lookup(_ grid: [Double], _ volume: Double) -> Double {
        guard volume > 0 else { return 0 }
        var lo = 0, hi = grid.count - 1
        while hi - lo > 1 {
            let m = (lo + hi) / 2
            if grid[m] < volume { lo = m } else { hi = m }
        }
        let step = grid[hi] - grid[lo]
        return Double(lo) + (step > 0 ? (volume - grid[lo]) / step : 0)
    }
    static func levels(_ f: Double) -> (top: Double, tip: Double) {
        let p = max(0, min(1, f))
        return (lookup(table.top, table.load * (1-p)), 171 - lookup(table.pile, table.load * p))
    }
    static func vessel(_ height: Double, _ inset: Double) -> CGPath {
        let p = CGMutablePath(), r = max(2.5, radius(height) - inset)
        p.move(to: CGPoint(x: -r,y: -height))
        p.addCurve(to: CGPoint(x:r,y:-height), control1: CGPoint(x:-r*0.62,y:-height-9), control2: CGPoint(x:r*0.62,y:-height-9))
        for y in stride(from: -height, through: height, by: 0.75) {
            p.addLine(to: CGPoint(x: max(2.5, radius(y)-inset), y:y))
        }
        p.addLine(to: CGPoint(x:r,y:height))
        p.addCurve(to: CGPoint(x:-r,y:height), control1: CGPoint(x:r*0.65,y:height+10), control2: CGPoint(x:-r*0.65,y:height+10))
        for y in stride(from: height, through: -height, by: -0.75) {
            p.addLine(to: CGPoint(x:-max(2.5, radius(y)-inset), y:y))
        }
        p.closeSubpath()
        return p.copy()!
    }
}

private struct SandRandom {
    var value: UInt32
    mutating func next() -> Double {
        value = value &* 1664525 &+ 1013904223
        return Double(value) / 4294967296
    }
}

// 所有路径都以颈口为原点，y 轴向下。静态玻璃和纹理按深浅各缓存一份。
enum SandPaint {
    private static let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
    private typealias Stop = (CGFloat, CGColor)
    static func color(_ hex: Int, _ alpha: Int = 255) -> CGColor {
        let r = CGFloat((hex >> 16) & 255) / 255
        let g = CGFloat((hex >> 8) & 255) / 255
        let b = CGFloat(hex & 255) / 255
        return CGColor(colorSpace: rgb, components: [r,g,b,CGFloat(alpha)/255])!
    }
    private static func gradient(_ points: [Stop]) -> CGGradient {
        CGGradient(colorsSpace: rgb, colors: points.map { $0.1 } as CFArray,
                   locations: points.map { $0.0 })!
    }
    private static func linear(_ c: CGContext, _ x: Double, _ y: Double, _ u: Double, _ v: Double, _ stops: [Stop]) {
        c.drawLinearGradient(gradient(stops), start: CGPoint(x:x,y:y), end: CGPoint(x:u,y:v),
                             options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    private static func halo(_ c: CGContext, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ first: CGColor, _ last: CGColor) {
        c.saveGState()
        c.translateBy(x:x,y:y); c.scaleBy(x:w,y:h)
        c.drawRadialGradient(gradient([(0,first),(1,last)]), startCenter:.zero, startRadius:0.02,
                             endCenter:.zero, endRadius:1, options:[.drawsBeforeStartLocation])
        c.restoreGState()
    }
    private static func ellipse(_ y: Double,_ rx: Double,_ ry: Double) -> CGRect {
        CGRect(x:-rx,y:y-ry,width:2*rx,height:2*ry)
    }
    private static func edgeStroke(_ c: CGContext,_ y: Double,_ rx: Double,_ ry: Double,_ paint: CGColor,_ line: Double) {
        c.setStrokeColor(paint); c.setLineWidth(line); c.strokeEllipse(in: ellipse(y,rx,ry))
    }
    private static func stripe(_ c: CGContext,_ a: Int,_ b: Int,_ offset: Double,_ width: Double,_ paint: CGColor) {
        let p = CGMutablePath()
        func x(_ y: Int) -> Double { max(1, SandShape.radius(Double(y))-offset) }
        p.move(to: CGPoint(x:x(a),y:Double(a)))
        for j in a..<b { p.addLine(to:CGPoint(x:x(j),y:Double(j))) }
        for j in stride(from:b,to:a,by:-1) {
            let s = sin(Double.pi * Double(j-a) / Double(b-a))
            p.addLine(to:CGPoint(x:x(j)-width*pow(max(0,s),0.78),y:Double(j)))
        }
        p.closeSubpath(); c.setFillColor(paint); c.addPath(p); c.fillPath()
    }

    // CGImage 的原始坐标向上，明确翻转，避免把纹理和椭圆口沿上下颠倒。
    private static func bitmap(_ body:(CGContext)->Void) -> CGImage {
        let c = CGContext(data:nil,width:768,height:1032,bitsPerComponent:8,bytesPerRow:0,
                          space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x:384,y:516); c.scaleBy(x:2.4,y:-2.4)
        body(c)
        return c.makeImage()!
    }
    private static func place(_ c: CGContext,_ image: CGImage,_ alpha: Double) {
        c.saveGState(); c.setAlpha(alpha); c.scaleBy(x:1,y:-1)
        c.interpolationQuality = .high
        c.draw(image,in:CGRect(x:-160,y:-215,width:320,height:430))
        c.restoreGState()
    }

    private struct Layers: @unchecked Sendable {
        // 初始化后只访问不可变快照，绘制上下文没有在线程间共享。
        let inside: CGPath
        let back: CGImage, front: CGImage, texture: CGImage
        init(dark: Bool) {
            inside = SandShape.vessel(171,5.5)
            let shell = SandShape.vessel(181,0)
            let light = dark ? 0xceeaff : 0xffffff
            let cold = dark ? 0x81c5f2 : 0x72ade0
            let edge = dark ? 0x99d7ff : 0x87b6dc
            back = bitmap { c in
                halo(c,2,190,155,16,dark ? color(0x061321,0xc4) : color(0x789fc4,0x37),color(0x7996b0,0))
                halo(c,1,187,116,6,dark ? color(0x64b6ee,0x31) : color(0x559ddb,0x66),color(0x71bafb,0))
                halo(c,0,187,84,3,color(light,0xa8),color(light,0))
                c.saveGState(); c.addPath(shell); c.clip()
                linear(c,-124,0,124,0,[(0,color(cold,0x46)),(0.055,color(cold,0x0b)),(0.18,color(light,0x25)),
                    (0.34,color(cold,0x0e)),(0.54,color(light,0x11)),(0.72,color(cold,0x14)),
                    (0.88,color(light,0x29)),(1,color(cold,0x53))])
                c.restoreGState()
                c.saveGState(); c.setLineWidth(1.1); c.addPath(shell); c.replacePathWithStrokedPath(); c.clip()
                linear(c,0,-190,0,190,[(0,color(edge,0xbe)),(0.25,color(edge,0x74)),(0.42,color(edge,0x58)),
                    (0.49,color(edge,0x17)),(0.53,color(edge,0x1a)),(0.72,color(edge,0x83)),(1,color(edge,0xbd))])
                c.restoreGState()
                for flip in [-1.0,1.0] {
                    c.saveGState(); c.scaleBy(x:1,y:flip)
                    c.saveGState(); c.addEllipse(in:ellipse(178,107,8.8)); c.clip()
                    linear(c,-108,0,108,0,[(0,color(cold,0x88)),(0.07,color(light,0xd0)),(0.27,color(cold,0x27)),
                        (0.53,color(light,0x9b)),(0.75,color(cold,0x3d)),(0.92,color(light,0xcf)),(1,color(cold,0x98))])
                    c.restoreGState()
                    edgeStroke(c,178,107,8.8,color(edge,0x64),0.7)
                    c.setFillColor(dark ? color(0x9edafa,0x12) : color(0xf7fcff,0xae)); c.fillEllipse(in:ellipse(176,102,5.4))
                    edgeStroke(c,176,102,5.4,color(edge,0x6d),0.7)
                    c.restoreGState()
                }
            }
            front = bitmap { c in
                for flip in [-1.0,1.0] {
                    c.saveGState(); c.scaleBy(x:1,y:flip)
                    for side in [-1.0,1.0] {
                        c.saveGState(); c.scaleBy(x:side,y:1)
                        stripe(c,10,179,1.7,3.5,color(light,0xd6))
                        stripe(c,35,176,5.3,1.1,color(cold,0x71))
                        stripe(c,37,158,side>0 ? 15:12,side>0 ? 5:8.2,color(light,dark ? 0x20:0x9b))
                        stripe(c,71,147,side>0 ? 24:23,1.9,color(light,dark ? 0x35:0xa9))
                        stripe(c,110,174,8,1.6,color(light,0xcc))
                        stripe(c,12,118,9.8,0.9,color(light,0xb9))
                        c.restoreGState()
                    }
                    c.move(to:CGPoint(x:-110,y:176)); c.addCurve(to:CGPoint(x:110,y:176),control1:CGPoint(x:-80,y:185),control2:CGPoint(x:76,y:186))
                    c.setLineWidth(2.4); c.setStrokeColor(color(light,0x8a)); c.strokePath()
                    c.move(to:CGPoint(x:-106,y:180)); c.addCurve(to:CGPoint(x:106,y:180),control1:CGPoint(x:-71,y:190),control2:CGPoint(x:70,y:190))
                    c.setLineWidth(0.7); c.setStrokeColor(color(edge,0xa8)); c.strokePath()
                    c.restoreGState()
                }
                c.setFillColor(color(light,dark ? 0x14:0x40)); c.fillEllipse(in:ellipse(-180,107.3,7.8))
                edgeStroke(c,-180,107.3,7.8,color(edge,0x89),1)
                edgeStroke(c,-181.8,104.5,6.2,color(light,0xbd),1.2)
                edgeStroke(c,-180.2,99,4.8,color(cold,0x4f),0.65)
                c.addPath(shell); c.clip()
                linear(c,-113,0,117,0,[(0,color(cold,0x12)),(0.11,color(light,0x15)),(0.34,color(light,5)),
                                       (0.6,color(cold,5)),(0.88,color(light,0x20)),(1,color(cold,0x19))])
            }
            texture = bitmap { c in
                let grains = [color(0xffffff),color(0x3f9fde),color(0x057ccb)]
                var rng = SandRandom(value:937)
                for _ in 0..<57300 {
                    let x = rng.next()*241-120.5, y = rng.next()*358-179, size = 0.27+rng.next()*0.89
                    c.setAlpha((0.12+rng.next()*0.66)*(dark ? 0.75 : 1))
                    let t = rng.next()
                    c.setFillColor(grains[t<0.48 ? 0:(t<0.89 ? 1:2)])
                    c.fill(CGRect(x:x,y:y,width:size,height:size*0.92))
                }
            }
        }
    }
    private static let day = Layers(dark:false)
    private static let night = Layers(dark:true)
    private static func topY(_ x: Double,_ height: Double) -> Double {
        let a = x/120
        return -height + SandShape.dip(x) + 2.4 * (1-a*a) + cos(x*0.17)*0.22
    }
    /// 只在进度或主题变化时重建沙堆。流动粒子单独绘制。
    private static func sand(_ c: CGContext, _ f: Double, _ dark: Bool, _ layers: Layers) {
        let (height,tip) = SandShape.levels(f)
        c.saveGState(); c.addPath(layers.inside); c.clip()
        if f < 0.999999 {
            c.saveGState(); c.move(to:CGPoint(x:-126,y:0))
            for j in -126...126 {
                let x = Double(j)
                c.addLine(to:CGPoint(x:x,y:topY(x,height)+sin(x*2.5)*0.24))
            }
            c.addLine(to:CGPoint(x:126,y:0)); c.closePath(); c.clip()
            c.clip(to:CGRect(x:-135,y:-180,width:270,height:181))
            c.setAlpha(0.85)
            if dark {
                linear(c,0,-height,0,0,[(0,color(0x98d9fc)),(0.54,color(0x549fd9)),(1,color(0x3e83c0))])
            } else {
                linear(c,0,-height,0,0,[(0,color(0xb4e3ff)),(0.4,color(0x9bd7ff)),(0.85,color(0x79bdf3)),(1,color(0x5caee3))])
            }
            halo(c,-5,-height*0.69,102,66,dark ? color(0xc2f0ff,0x42):color(0xeffaff,0xb0),color(0xc0edff,0))
            place(c,layers.texture,0.51*0.85)
            c.restoreGState()
            c.saveGState()
            c.move(to:CGPoint(x:-121,y:topY(-121,height)))
            for j in -120...121 { let x = Double(j); c.addLine(to:CGPoint(x:x,y:topY(x,height))) }
            for j in (-121...121).reversed() {
                let x = Double(j), u = x/120
                c.addLine(to:CGPoint(x:x,y:-height+0.38*SandShape.dip(x)-4*(1-u*u)))
            }
            c.closePath(); c.clip(); c.setAlpha(0.85*0.76)
            linear(c,-110,0,110,0,[(0,color(0xa5dafe)),(0.29,color(0xcfefff)),(0.5,color(0x87c6f2)),
                                   (0.77,color(0xdeeffa)),(1,color(0x98d2fa))])
            c.restoreGState()
        }
        if f > 0.000001 {
            c.saveGState(); c.move(to:CGPoint(x:-125,y:185))
            for j in -125...125 {
                let x = Double(j)
                let y = tip + SandShape.cone(x) + 0.4*sin(x*0.24) + 0.24*cos(x*2.7)
                c.addLine(to:CGPoint(x:x,y:y))
            }
            c.addLine(to:CGPoint(x:125,y:185)); c.closePath(); c.clip(); c.setAlpha(0.85)
            if dark {
                linear(c,-115,0,118,0,[(0,color(0x3274a9)),(0.29,color(0x5eacdf)),(0.62,color(0x86c3ef)),
                                       (0.89,color(0x61a4cf)),(1,color(0x3a77a8))])
            } else {
                linear(c,-115,0,118,0,[(0,color(0x6bb8ed)),(0.27,color(0xa2d9ff)),(0.62,color(0xbce7ff)),
                                       (0.84,color(0x99d4ff)),(1,color(0x66b6ef))])
            }
            linear(c,0,tip,0,182,[(0,color(0xe1f6ff,0x61)),(0.39,color(0xafdfff,0x10)),
                                   (0.89,color(0x369fe6,0x35)),(1,color(0x1571c0,0x4f))])
            halo(c,-17,tip+10,66,28,color(0xf6fdff,0x89),color(0xbbe9ff,0))
            place(c,layers.texture,0.51*0.85)
            c.restoreGState()
        }
        c.restoreGState()
    }
    private final class SurfaceCache: @unchecked Sendable {
        // 无论窗口开多久，最多保留最近一张沙量图。
        private let lock = NSLock()
        private var last: (ratio: Double, dark: Bool, art: CGImage)?
        func image(_ f: Double, _ dark: Bool, _ layers: Layers) -> CGImage {
            lock.lock(); defer { lock.unlock() }
            if let last, last.ratio == f && last.dark == dark { return last.art }
            let base = bitmap { c in
                place(c,layers.back,0.84)
                sand(c,f,dark,layers)
            }
            last = (f,dark,base)
            return base
        }
    }
    private static let cache = SurfaceCache()
    private static func particles(_ c: CGContext,_ tip: Double,_ time: Double,_ dark: Bool) {
        var rng = SandRandom(value:8238)
        let z = max(1,tip)
        let darkGrain = color(0x369ee6), brightGrain = color(dark ? 0xd5f4ff:0x8dccfa)
        c.saveGState(); c.setAlpha(0.85*0.7)
        c.clip(to:CGRect(x:-0.53,y:-2,width:1.06,height:z+4))
        linear(c,0,-5,0,z,[(0,color(0x60b4ef,0xcf)),(0.45,color(0x79cbfc,0x7d)),(1,color(0x66bcf7,0x70))])
        c.restoreGState()
        for _ in 0..<104 {
            let q = (rng.next()+time*(1.23+rng.next()*0.54)).truncatingRemainder(dividingBy:1)
            let d = q*(0.29+0.71*q)
            let x = (rng.next()+rng.next()-1)*(1.7+d*2.2)
            let size = 0.39+rng.next()*0.9
            c.setAlpha(0.85*(0.25+rng.next()*0.74))
            c.setFillColor(rng.next()<0.5 ? darkGrain:brightGrain)
            c.fill(CGRect(x:x,y:d*z,width:size,height:size*(1.23+d*0.88)))
        }
        c.setFillColor(color(dark ? 0xd0eefb:0x52b3f1))
        for _ in 0..<30 {
            let q = (rng.next()+time*(0.99+rng.next()*1.24)).truncatingRemainder(dividingBy:1)
            let sign = rng.next()<0.5 ? 1.0 : -1.0
            let x = sign*q*(4+rng.next()*10), y = tip-18*q*(1-q)+SandShape.cone(x)*q
            c.setAlpha(0.85*(1-q)*0.89)
            c.fill(CGRect(x:x,y:y,width:1.13,height:1.15))
        }
        c.setFillColor(color(0xf3fcff))
        for i in 0..<39 {
            let x = (rng.next()-0.5)*177
            let y = tip+SandShape.cone(x)+rng.next()*19
            let wave = sin(Double(i)+time*(1+rng.next()))
            c.setAlpha(0.85*pow((wave+1)*0.5,6)*0.85)
            c.fill(CGRect(x:x,y:y,width:1.5,height:1.2))
        }
    }

    // 输入坐标以视图左上角为原点，y 向下。按比例缩放，不能横向拉伸。
    static func draw(in c: CGContext, size: CGSize, dark: Bool, fraction: Double?, motion: Double, stream: Bool) {
        let scale = min((size.height-8)/431,(size.width-24)/320,1.19)
        guard scale > 0 else { return }
        let layers = dark ? night : day
        c.saveGState(); defer { c.restoreGState() }
        c.translateBy(x:size.width/2,y:size.height/2); c.scaleBy(x:scale,y:scale)
        guard let fraction else {
            place(c,layers.back,0.72); place(c,layers.front,0.72)
            return
        }
        let f = max(0,min(1,fraction))
        place(c,cache.image(f,dark,layers),1)
        if stream && f < 1 {
            c.saveGState(); c.addPath(layers.inside); c.clip()
            particles(c,SandShape.levels(f).tip,max(0,motion),dark)
            c.restoreGState()
        }
        place(c,layers.front,0.84)
    }
}
