import AppKit
import DayCore
import SwiftUI

enum Theme {
    static let accent = Color(hex: "#2F7BF5")
    static let accentStrong = Color(hex: "#1F6BEB")
    static let heroTop = dynamic(light: NSColor(srgbRed: 0.910, green: 0.949, blue: 1, alpha: 1),
                                 dark: NSColor(srgbRed: 0.106, green: 0.141, blue: 0.200, alpha: 1))
    static let heroBottom = dynamic(light: NSColor(srgbRed: 0.827, green: 0.902, blue: 1, alpha: 1),
                                    dark: NSColor(srgbRed: 0.086, green: 0.125, blue: 0.180, alpha: 1))
    static let sidebarTop = dynamic(light: NSColor(srgbRed: 0.957, green: 0.969, blue: 0.992, alpha: 1),
                                    dark: NSColor(srgbRed: 0.098, green: 0.102, blue: 0.118, alpha: 1))
    static let sidebarBottom = dynamic(light: NSColor(srgbRed: 0.914, green: 0.937, blue: 0.976, alpha: 1),
                                       dark: NSColor(srgbRed: 0.078, green: 0.082, blue: 0.094, alpha: 1))
    static let background = dynamic(light: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
                                    dark: NSColor(srgbRed: 0.10, green: 0.10, blue: 0.11, alpha: 1))
    static let card = dynamic(light: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
                              dark: NSColor(srgbRed: 0.145, green: 0.145, blue: 0.16, alpha: 1))
    static let subtle = Color(nsColor: .separatorColor).opacity(0.45)
    static let secondaryText = Color(nsColor: .secondaryLabelColor)
    static let tertiaryText = Color(nsColor: .tertiaryLabelColor)
    static let green = Color(hex: "#2FA46B")
    static let orange = Color(hex: "#F08A24")
    static let purple = Color(hex: "#8B5CF6")
    static let red = Color(hex: "#E35555")
    static let blue = Color(hex: "#3D7EF0")
    static let star = Color(hex: "#F2B544")
    static let entertainmentBlue = Color(hex: "#0873F7")
    static let ink = dynamic(light: NSColor(srgbRed: 0.063, green: 0.137, blue: 0.220, alpha: 1),
                             dark: NSColor(srgbRed: 0.925, green: 0.965, blue: 1, alpha: 1))
    static let inkMuted = dynamic(light: NSColor(srgbRed: 0.180, green: 0.260, blue: 0.340, alpha: 0.85),
                                  dark: NSColor(srgbRed: 0.800, green: 0.860, blue: 0.920, alpha: 0.85))
    static let overInk = dynamic(light: NSColor(srgbRed: 0.667, green: 0.369, blue: 0.125, alpha: 1),
                                 dark: NSColor(srgbRed: 1, green: 0.753, blue: 0.518, alpha: 1))
    static let sandTop = dynamic(light: NSColor(srgbRed: 0.690, green: 0.890, blue: 1, alpha: 1),
                                 dark: NSColor(srgbRed: 0.596, green: 0.851, blue: 0.988, alpha: 1))
    static let sandBottom = dynamic(light: NSColor(srgbRed: 0.475, green: 0.741, blue: 0.953, alpha: 1),
                                    dark: NSColor(srgbRed: 0.329, green: 0.624, blue: 0.851, alpha: 1))
    static let glassStroke = dynamic(light: NSColor(srgbRed: 0.420, green: 0.620, blue: 0.790, alpha: 0.72),
                                     dark: NSColor(srgbRed: 0.480, green: 0.690, blue: 0.850, alpha: 0.65))
    static let glassHighlight = dynamic(light: NSColor(white: 1, alpha: 0.82),
                                        dark: NSColor(white: 1, alpha: 0.20))
    static let waterStart = Color(hex: "#4F94F4")
    static let waterEnd = Color(hex: "#A9D0FF")
    static let railBackground = dynamic(light: NSColor(srgbRed: 0.972, green: 0.978, blue: 0.990, alpha: 1),
                                        dark: NSColor(srgbRed: 0.115, green: 0.115, blue: 0.13, alpha: 1))
    static let selectedNav = dynamic(light: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.82),
                                     dark: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.10))
    static let inputBackground = dynamic(light: NSColor(srgbRed: 0.945, green: 0.960, blue: 0.978, alpha: 1),
                                         dark: NSColor(srgbRed: 0.175, green: 0.175, blue: 0.195, alpha: 1))
    static let focusTop = Color(nsColor: .windowBackgroundColor)
    static let focusBottom = dynamic(light: NSColor(srgbRed: 0.918, green: 0.949, blue: 1, alpha: 1),
                                     dark: NSColor(srgbRed: 0.078, green: 0.106, blue: 0.153, alpha: 1))

    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil, dynamicProvider: { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }))
    }

    static func categoryColor(_ hex: String?) -> Color {
        guard let hex, !hex.isEmpty else { return accent }
        return Color(hex: hex)
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b, a: Double
        switch cleaned.count {
        case 8:
            r = Double((value >> 24) & 0xFF) / 255
            g = Double((value >> 16) & 0xFF) / 255
            b = Double((value >> 8) & 0xFF) / 255
            a = Double(value & 0xFF) / 255
        case 6:
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
            a = 1
        default:
            r = 0.18; g = 0.48; b = 0.96; a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

extension Appearance {
    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct PageTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 32, weight: .bold))
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }
}

struct SectionTitle: View {
    let title: String
    var trailing: AnyView?

    init(_ title: String) {
        self.title = title
        self.trailing = nil
    }

    init<T: View>(_ title: String, @ViewBuilder trailing: () -> T) {
        self.title = title
        self.trailing = AnyView(trailing())
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 19, weight: .semibold))
            Spacer()
            if let trailing { trailing }
        }
    }
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 18
    var radius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.card)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(Theme.subtle, lineWidth: 1)
                    )
            )
    }
}

extension View {
    func card(padding: CGFloat = 18, radius: CGFloat = 14) -> some View {
        modifier(CardBackground(padding: padding, radius: radius))
    }

    func pagePadding() -> some View {
        padding(.horizontal, 28)
    }
}

struct IconCircle: View {
    let symbol: String
    var color: Color = Theme.accent
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.12), in: Circle())
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    var message: String?

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Theme.tertiaryText)
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
            if let message {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var fill: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(fill.opacity(configuration.isPressed ? 0.8 : 1), in: Capsule())
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Theme.accent.opacity(configuration.isPressed ? 0.16 : 0.09), in: Capsule())
    }
}

struct DateStepper: View {
    let date: LocalDate
    let calendar: AppCalendar
    var today: LocalDate? = nil
    var onPrevious: () -> Void
    var onNext: () -> Void
    var onToday: (() -> Void)?
    var onCenterTap: (() -> Void)?
    var showsYear: Bool = false

    static func showsTodayButton(date: LocalDate, today: LocalDate?) -> Bool {
        guard let today else { return false }
        return date != today
    }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onPrevious) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.secondaryText)

            if let onCenterTap {
                Button(action: onCenterTap) {
                    HStack(spacing: 4) {
                        Text(showsYear ? date.chineseFull : calendar.headerTitle(for: date))
                        Image(systemName: "calendar")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    .font(.system(size: 15, weight: .medium))
                    .frame(minWidth: 150)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("点击选择年月日")
            } else {
                Text(showsYear ? date.chineseFull : calendar.headerTitle(for: date))
                    .font(.system(size: 15, weight: .medium))
                    .frame(minWidth: 150)
            }

            Button(action: onNext) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.secondaryText)

            if let onToday, Self.showsTodayButton(date: date, today: today) {
                Button("回到今天", action: onToday)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .padding(.leading, 2)
            }
        }
    }
}

struct SegmentedControl<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { option in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { selection = option.0 }
                } label: {
                    Text(option.1)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .frame(minWidth: 48)
                        .background {
                            if selection == option.0 {
                                Capsule().fill(Theme.accent)
                                    .shadow(color: Theme.accent.opacity(0.25), radius: 3, y: 1)
                            }
                        }
                        .foregroundStyle(selection == option.0 ? Color.white : Theme.secondaryText)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color(nsColor: .quaternaryLabelColor).opacity(0.35), in: Capsule())
    }
}

struct TimeField: View {
    @Binding var minute: Int?
    var placeholder: String = "时间"
    var allowEmpty = true
    var onChange: ((Int?) -> Void)? = nil

    @State private var showingPicker = false
    @State private var hour = 9
    @State private var minutePart = 0

    var body: some View {
        Button {
            syncFromValue()
            showingPicker = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "clock")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                Text(minute.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) } ?? placeholder)
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(minute == nil ? Theme.tertiaryText : .primary)
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.inputBackground))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.subtle, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showingPicker, arrowEdge: .bottom) {
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    VStack(spacing: 2) {
                        Text("时").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                        WheelColumn(values: Array(0..<24), selection: $hour, wraps: true)
                    }
                    Text(":")
                        .font(.system(size: 17, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.top, 14)
                    VStack(spacing: 2) {
                        Text("分").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
                        WheelColumn(values: Array(0..<60), selection: $minutePart, wraps: true)
                    }
                }
                HStack {
                    if allowEmpty {
                        Button("清除时间") {
                            minute = nil
                            onChange?(nil)
                            showingPicker = false
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                    }
                    Spacer()
                    Button("完成") {
                        minute = hour * 60 + minutePart
                        onChange?(minute)
                        showingPicker = false
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(12)
            .frame(width: 196)
        }
        .onAppear { syncFromValue() }
        .onChange(of: minute) { _, _ in if !showingPicker { syncFromValue() } }
        .help("滚动鼠标滚轮选择时间，精确到分钟，00:00 与 23:59 自动循环；留空表示不排时间")
    }

    private func syncFromValue() {
        if let minute {
            hour = min(23, max(0, minute / 60))
            minutePart = min(59, max(0, minute % 60))
        } else {
            hour = 9
            minutePart = 0
        }
    }
}

struct StatPill: View {
    let symbol: String
    let text: String
    var color: Color = Theme.accent

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.1), in: Capsule())
    }
}

extension LocalDate {
    var shortWeekday: String {
        let names = ["一", "二", "三", "四", "五", "六", "日"]
        let calendar = AppCalendar()
        return "周" + names[weekdayIndex(calendar: calendar)]
    }
}

extension Color {
    /// Stores the picker selection as a `#RRGGBB` string for the category table.
    var hexString: String {
        guard let rgb = NSColor(self).usingColorSpace(.sRGB) else { return "#5B8DEF" }
        return String(format: "#%02X%02X%02X",
                      Int((rgb.redComponent * 255).rounded()),
                      Int((rgb.greenComponent * 255).rounded()),
                      Int((rgb.blueComponent * 255).rounded()))
    }
}

// MARK: - Window metrics

struct WindowWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 1180
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct WindowWidthEnvironmentKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1180
}

extension EnvironmentValues {
    var windowWidth: CGFloat {
        get { self[WindowWidthEnvironmentKey.self] }
        set { self[WindowWidthEnvironmentKey.self] = newValue }
    }
}
