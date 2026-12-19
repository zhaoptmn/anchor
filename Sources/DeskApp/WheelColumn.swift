import AppKit
import SwiftUI

/// Turns raw scroll-wheel deltas into discrete picker steps. Kept separate
/// from the AppKit view so the wheel feel is covered by unit tests.
struct WheelScrollAccumulator {
    static let preciseStep: Double = 8

    private(set) var accumulated: Double = 0

    /// A positive result moves the selection down (to the next value).
    mutating func consume(delta: CGFloat, precise: Bool) -> Int {
        guard delta.isFinite, abs(delta) > 0.001 else { return 0 }
        if !precise {
            return delta > 0 ? -1 : 1
        }
        accumulated += Double(delta)
        var steps = 0
        while accumulated <= -Self.preciseStep {
            steps += 1
            accumulated += Self.preciseStep
        }
        while accumulated >= Self.preciseStep {
            steps -= 1
            accumulated -= Self.preciseStep
        }
        return steps
    }

    mutating func reset() {
        accumulated = 0
    }
}

enum WheelScroll {
    static func index(after steps: Int, current: Int, count: Int, wraps: Bool = false) -> Int {
        guard count > 0 else { return 0 }
        if wraps {
            let next = (current + steps) % count
            return next < 0 ? next + count : next
        }
        return min(count - 1, max(0, current + steps))
    }
}

/// macOS 没有原生滚轮选择器。这里用 AppKit 自绘 5 行数字并直接处理
/// `scrollWheel(with:)`，鼠标滚轮、触控板双指滚动都能逐格选择；点击任意
/// 一行也可以直接定位。拖动不再改变数值。
struct WheelColumn: View {
    let values: [Int]
    @Binding var selection: Int
    var wraps = false

    var body: some View {
        WheelColumnRepresentable(values: values, selection: $selection, wraps: wraps)
            .frame(width: 54, height: 140)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(Theme.inputBackground)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(Theme.subtle, lineWidth: 1)
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(
                LinearGradient(stops: [
                    .init(color: Theme.inputBackground.opacity(0.95), location: 0),
                    .init(color: .clear, location: 0.24),
                    .init(color: .clear, location: 0.76),
                    .init(color: Theme.inputBackground.opacity(0.95), location: 1)
                ], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            )
            .help("滚动鼠标滚轮选择")
    }
}

private struct WheelColumnRepresentable: NSViewRepresentable {
    let values: [Int]
    @Binding var selection: Int
    let wraps: Bool

    func makeNSView(context: Context) -> WheelColumnNSView {
        let view = WheelColumnNSView()
        view.values = values
        view.wraps = wraps
        view.selectedValue = selection
        view.onSelect = { selection = $0 }
        return view
    }

    func updateNSView(_ view: WheelColumnNSView, context: Context) {
        view.values = values
        view.wraps = wraps
        view.selectedValue = selection
        view.onSelect = { selection = $0 }
    }
}

private final class WheelColumnNSView: NSView {
    var values: [Int] = [] {
        didSet { needsDisplay = true }
    }
    var selectedValue: Int = 0 {
        didSet { needsDisplay = true }
    }
    var wraps = false {
        didSet { needsDisplay = true }
    }
    var onSelect: ((Int) -> Void)?

    private let rowHeight: CGFloat = 28
    private let visibleRows = 5
    private var accumulator = WheelScrollAccumulator()

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard bounds.width > 0, values.count > 0 else { return }
        let selectedIndex = values.firstIndex(of: selectedValue) ?? 0
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center

        for offset in -2...2 {
            let rawIndex = selectedIndex + offset
            let index: Int
            if values.indices.contains(rawIndex) {
                index = rawIndex
            } else if wraps {
                index = ((rawIndex % values.count) + values.count) % values.count
            } else {
                continue
            }
            let row = NSRect(x: 0, y: CGFloat(offset + 2) * rowHeight,
                             width: bounds.width, height: rowHeight)
            if offset == 0 {
                NSColor.controlAccentColor.withAlphaComponent(0.10).setFill()
                NSBezierPath(roundedRect: row.insetBy(dx: 5, dy: 3), xRadius: 5, yRadius: 5).fill()
            }
            let font = offset == 0
                ? NSFont.systemFont(ofSize: 16, weight: .semibold)
                : NSFont.systemFont(ofSize: 13, weight: .regular)
            let color = offset == 0
                ? NSColor.controlAccentColor
                : NSColor.secondaryLabelColor.withAlphaComponent(0.75)
            let text = String(format: "%02d", values[index]) as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font, .foregroundColor: color, .paragraphStyle: paragraph
            ]
            let size = text.size(withAttributes: attributes)
            text.draw(in: NSRect(x: 0, y: row.midY - size.height / 2,
                                 width: bounds.width, height: size.height),
                      withAttributes: attributes)
        }
    }

    override func scrollWheel(with event: NSEvent) {
        let steps = accumulator.consume(delta: event.scrollingDeltaY,
                                      precise: event.hasPreciseScrollingDeltas)
        guard steps != 0 else { return }
        move(by: steps)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let row = Int(point.y / rowHeight)
        let offset = row - visibleRows / 2
        move(by: offset)
    }

    private func move(by steps: Int) {
        guard values.count > 0 else { return }
        let current = values.firstIndex(of: selectedValue) ?? 0
        let next = WheelScroll.index(after: steps, current: current, count: values.count,
                                     wraps: wraps)
        guard next != current else { return }
        selectedValue = values[next]
        onSelect?(values[next])
        needsDisplay = true
    }
}
