import AppKit
import CoreGraphics
import DayCore
import SwiftUI

extension NSColor {
    convenience init(reviewHex: String) {
        let cleaned = reviewHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b, a: CGFloat
        switch cleaned.count {
        case 8:
            r = CGFloat((value >> 24) & 0xFF) / 255
            g = CGFloat((value >> 16) & 0xFF) / 255
            b = CGFloat((value >> 8) & 0xFF) / 255
            a = CGFloat(value & 0xFF) / 255
        case 6:
            r = CGFloat((value >> 16) & 0xFF) / 255
            g = CGFloat((value >> 8) & 0xFF) / 255
            b = CGFloat(value & 0xFF) / 255
            a = 1
        default:
            r = 0.1; g = 0.13; b = 0.16; a = 1
        }
        self.init(srgbRed: r, green: g, blue: b, alpha: a)
    }
}

/// Palette of the review page, taken from Anchor-Review-Handoff tokens.json.
enum ReviewTheme {
    private static func d(_ light: String, _ dark: String) -> Color {
        Theme.dynamic(light: NSColor(reviewHex: light), dark: NSColor(reviewHex: dark))
    }

    static let paper = d("#ffffff", "#1d1e21")
    static let soft = d("#f7f9fc", "#26282c")
    static let glass = d("#f0f3f8", "#32353a")
    static let ink = d("#19202a", "#f6f7fb")
    static let mid = d("#566272", "#b7bfcb")
    static let faint = d("#697587", "#a5b0c0")
    static let line = d("#e2e7ee", "#393c43")
    static let rule = d("#eceff4", "#34383e")
    static let separator = d("#d8dfe9", "#3e4149")
    static let cta = d("#0869e1", "#75baff")
    static let op = d("#0874f9", "#1075ec")
    static let tint = d("#eaf3ff", "#1e3a56")
    static let pink = d("#ba355d", "#ffa6bd")
    static let contrast = Color.white
    static let shadow = d("#364d6d13", "#00000033")
    static let track = d("#e9eff5", "#3a424a")
    static let lilac = d("#7354ca", "#c6affe")
    static let rowHover = d("#f8faff", "#23262b")
    static let legendShadow = d("#0a224523", "#01041060")
    static let darkOverlay = Color.black.opacity(0.38)

    static let transition = Animation.easeInOut(duration: 0.225)
    static let slide = Animation.easeInOut(duration: 0.225)
    static let flip = Animation.easeInOut(duration: 0.35)
    static let day = Animation.easeInOut(duration: 0.48)
    static let save = Animation.easeOut(duration: 0.65)
    static let sparks = Animation.easeOut(duration: 0.96)
}

/// Geometry shared by the six petal hit targets. The design places each
/// target 28.8% of the flower side from the center, with a diameter of 26%.
enum ReviewFlowerHitGeometry {
    static let radiusFraction: CGFloat = 0.288
    static let diameterFraction: CGFloat = 0.26

    static func diameter(side: CGFloat) -> CGFloat {
        side * diameterFraction
    }

    static func offset(for metric: ReviewMetric, side: CGFloat) -> CGSize {
        let radians = CGFloat(metric.flowerAngle * .pi / 180)
        let radius = side * radiusFraction
        return CGSize(width: CoreGraphics.cos(radians) * radius,
                      height: CoreGraphics.sin(radians) * radius)
    }

    /// Returns the petal under a top-left-origin point, or `nil` for the gap
    /// between petals. Adjacent circles do not overlap at the reference ratios.
    static func metric(at point: CGPoint, side: CGFloat) -> ReviewMetric? {
        let radius = diameter(side: side) / 2
        for metric in ReviewMetric.allCases {
            let offset = offset(for: metric, side: side)
            let center = CGPoint(x: side / 2 + offset.width, y: side / 2 + offset.height)
            if hypot(point.x - center.x, point.y - center.y) <= radius {
                return metric
            }
        }
        return nil
    }
}

extension ReviewMetric {
    var shortTitle: String {
        switch self {
        case .tasks: return "任务"
        case .focus: return "专注"
        case .training: return "运动"
        case .meals: return "用餐"
        case .water: return "饮水"
        case .game: return "娱乐"
        }
    }

    var inkColor: Color {
        switch self {
        case .tasks: return ReviewTheme.d("#367ffc", "#80b2ff")
        case .focus: return ReviewTheme.d("#9071ed", "#b99afa")
        case .training: return ReviewTheme.d("#2eb98d", "#6ce0b6")
        case .meals: return ReviewTheme.d("#f4a53f", "#ffc578")
        case .water: return ReviewTheme.d("#28afe1", "#68d6fc")
        case .game: return ReviewTheme.d("#ed7796", "#ff9cbc")
        }
    }

    var deepColor: Color {
        switch self {
        case .tasks: return ReviewTheme.d("#1465d5", "#c7ddff")
        case .focus: return ReviewTheme.d("#724dd4", "#e1d3ff")
        case .training: return ReviewTheme.d("#11805e", "#bdf3df")
        case .meals: return ReviewTheme.d("#ae5b0b", "#ffe1ba")
        case .water: return ReviewTheme.d("#047ea8", "#c5f1ff")
        case .game: return ReviewTheme.d("#be436b", "#ffd6e2")
        }
    }

    var symbolName: String {
        switch self {
        case .tasks: return "checkmark.circle"
        case .focus: return "timer"
        case .training: return "dumbbell"
        case .meals: return "fork.knife"
        case .water: return "drop"
        case .game: return "gamecontroller"
        }
    }

    /// Clockwise degrees from the right, as specified by the handoff.
    var flowerAngle: Double {
        switch self {
        case .tasks: return -90
        case .focus: return -30
        case .training: return 150
        case .meals: return 90
        case .water: return 210
        case .game: return 30
        }
    }
}

extension ReviewTheme {
    /// The private one-line helper is not visible inside extensions above, so
    /// expose the same dynamic color helper for metric palettes.
    static func d(_ light: String, _ dark: String, file: StaticString = #fileID,
                  line: UInt = #line) -> Color {
        Theme.dynamic(light: NSColor(reviewHex: light), dark: NSColor(reviewHex: dark))
    }
}

extension ReviewMetric {
    /// The row's description used by VoiceOver and hover tooltips.
    func contextText(for day: ReviewDay) -> String {
        guard let value = day.value(for: self) else { return "暂无记录" }
        switch self {
        case .tasks:
            let completed = day.completedTaskCount
            return "计划 \(day.taskMarkers.count) 项，完成 \(completed) 项"
        case .focus:
            return "\(day.focusEntries.count) 段专注"
        case .training:
            return "\(day.trainingEntries.count) 个动作，完成 \(value) 组"
        case .meals:
            return day.mealEntries.map { "\($0.mealType.text)：\($0.detailText)" }.joined(separator: "、")
        case .water:
            return "\(day.waterEntries.count) 次饮水"
        case .game:
            if let budget = day.gameBudgetMinutes {
                return "当天预算 \(budget) 分钟"
            }
            return "当天未设置预算"
        }
    }
}
