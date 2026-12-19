import DayCore
import SwiftUI

struct DietView: View {
    @EnvironmentObject private var model: AppModel
    @State private var customWater = ""
    @State private var showCustomWater = false
    @State private var showGoal = false
    @State private var goalText = ""
    @State private var newFood = ""
    @State private var addTarget: MealAddTarget?
    @State private var addFood = ""
    @State private var addServings = 1

    init() {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        if let raw = environment["LOCALDESK_DEMO_DIET_ADD"] {
            let parts = raw.split(separator: "-").map(String.init)
            if parts.count == 2,
               let type = MealType(rawValue: parts[0]),
               let kind = MealKind(rawValue: parts[1]) {
                _addTarget = State(initialValue: MealAddTarget(type: type, kind: kind))
                _addFood = State(initialValue: environment["LOCALDESK_DEMO_DIET_FOOD"] ?? "鸡胸肉")
                _addServings = State(initialValue: min(99, max(1, Int(environment["LOCALDESK_DEMO_DIET_SERVINGS"] ?? "") ?? 2)))
            }
        }
        #endif
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    MonthCalendarView(monthAnchor: model.dietDate,
                                      selected: model.dietDate,
                                      today: model.today,
                                      calendar: model.calendar,
                                      marks: CalendarMarks.diet(meals: model.dietCalendarMeals,
                                                                water: model.dietCalendarWater),
                                      onSelect: { model.setDietDate($0) },
                                      onMonth: { offset in
                                          let start = model.calendar.startOfMonth(containing: model.dietDate)
                                          model.setDietDate(start.adding(months: offset, calendar: model.calendar))
                                      })
                    ForEach(MealType.allCases) { type in
                        MealCard(type: type, addTarget: $addTarget,
                                 addFood: $addFood, addServings: $addServings)
                    }
                }
                .padding(.horizontal, 36)
                .padding(.top, 30)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .frame(maxWidth: .infinity)

            Rectangle().fill(Theme.subtle).frame(width: 1)
            waterRail
        }
        .sheet(isPresented: $model.showCopyPreview) { copyPreviewSheet }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("饮食计划")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-0.5)
                Spacer()
                Button { model.presentCopySourcePicker() } label: {
                    Label("复用日期", systemImage: "doc.on.doc")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            DateStepper(date: model.dietDate, calendar: model.calendar,
                        today: model.today,
                        onPrevious: { model.setDietDate(model.dietDate.adding(days: -1, calendar: model.calendar)) },
                        onNext: { model.setDietDate(model.dietDate.adding(days: 1, calendar: model.calendar)) },
                        onToday: { model.setDietDate(model.today) })
        }
    }

    private var waterRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                waterSection
                commonFoodSection
            }
            .padding(.horizontal, 24)
            .padding(.top, 32)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .frame(width: 296)
        .background(Theme.railBackground)
    }

    private var waterSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("饮水").font(.system(size: 17, weight: .semibold))
                Spacer()
                Button("目标") {
                    goalText = model.preferences.waterGoalML.map(String.init) ?? ""
                    showGoal.toggle()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
            }
            if showGoal {
                HStack(spacing: 6) {
                    TextField("每日目标 mL", text: $goalText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 110)
                    Button("保存") {
                        model.saveWaterGoal(goalText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Int(goalText))
                        showGoal = false
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                let total = model.waterTotal ?? 0
                if let goal = model.preferences.waterGoalML {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(total)").font(.system(size: 30, weight: .semibold).monospacedDigit())
                        Text("mL").font(.system(size: 12)).foregroundStyle(Theme.secondaryText)
                        Spacer()
                        Text("目标 \(goal) mL")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    waterProgress(total: total, goal: goal)
                    HStack {
                        Text(DietMath.waterRemaining(total: total, goal: goal) == 0
                             ? "今天的目标已经完成"
                             : "还差 \(DietMath.waterRemaining(total: total, goal: goal) ?? 0) mL")
                        Spacer()
                        Text("\(Int(DietMath.waterFraction(total: total, goal: goal) * 100))%")
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DietMath.waterRemaining(total: total, goal: goal) == 0
                                     ? Theme.green : Theme.accent)
                } else if let total = model.waterTotal {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(total)").font(.system(size: 30, weight: .semibold).monospacedDigit())
                        Text("mL").font(.system(size: 12)).foregroundStyle(Theme.secondaryText)
                    }
                    Text("还没有设置每日目标，点右上角「目标」即可开启进度。")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                } else {
                    Text("暂无记录")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(Theme.tertiaryText)
                    Text("设定每日目标后，这里会显示饮水进度。")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            HStack(spacing: 8) {
                Button("+250 mL") { model.addWater(250) }
                    .buttonStyle(PrimaryButtonStyle())
                Button("自定义") { showCustomWater.toggle() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            if showCustomWater {
                HStack(spacing: 6) {
                    TextField("mL", text: $customWater)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                    Button("记录") {
                        if let value = Int(customWater), value > 0 {
                            model.addWater(value)
                            customWater = ""
                            showCustomWater = false
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            if !model.waterToday.isEmpty {
                VStack(spacing: 0) {
                    ForEach(model.waterToday.reversed()) { entry in
                        HStack(spacing: 8) {
                            Text("\(entry.ml) mL").font(.system(size: 12))
                            Spacer()
                            if let time = model.calendar.timeText(minute: entry.timeMinute) {
                                Text(time).font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(Theme.tertiaryText)
                            }
                            Button {
                                model.deleteWater(entry)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(Theme.tertiaryText)
                                    .frame(width: 20, height: 20)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("删除这条饮水记录")
                        }
                        .padding(.vertical, 6)
                        RowDivider()
                    }
                }
            }
        }
    }

    private var commonFoodSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("常用食物").font(.system(size: 17, weight: .semibold))
            HStack(spacing: 6) {
                TextField("添加，例如 燕麦粥", text: $newFood)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .onSubmit(addCommonFood)
                Button("添加", action: addCommonFood)
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            if model.commonFoods.isEmpty {
                Text("记录实际饮食后会自动收进这里。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
            } else {
                FlowTags(items: model.commonFoods.map(\.name),
                         onDelete: { name in
                             if let food = model.commonFoods.first(where: { $0.name == name }) {
                                 model.deleteCommonFood(food)
                             }
                         }) { name in
                    if addTarget != nil {
                        addFood = name
                    } else {
                        addTarget = MealAddTarget(type: .breakfast, kind: .actual)
                        addFood = name
                        addServings = 1
                    }
                }
                Text("先点某一餐的「添加」，再点常用食物填入；也可以直接拖到计划 / 实际栏。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func addCommonFood() {
        let trimmed = newFood.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        model.addCommonFood(trimmed)
        newFood = ""
    }

    /// Same airy light-blue ramp as the home hero, reused for the water goal.
    private func waterProgress(total: Int, goal: Int) -> some View {
        let fraction = DietMath.waterFraction(total: total, goal: goal)
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.inputBackground)
                Capsule()
                    .fill(LinearGradient(colors: [Theme.waterStart, Theme.waterEnd],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, proxy.size.width * fraction))
                    .overlay(alignment: .trailing) {
                        if fraction > 0 {
                            Circle()
                                .fill(Color.white.opacity(0.9))
                                .frame(width: 6, height: 6)
                                .padding(.trailing, 3)
                        }
                    }
            }
        }
        .frame(height: 12)
        .overlay(Capsule().stroke(Theme.accent.opacity(0.12), lineWidth: 1))
        .animation(.easeOut(duration: 0.25), value: fraction)
    }

    private var copyPreviewSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("复用指定日期的饮食").font(.system(size: 17, weight: .semibold))
            Text("选择有「计划」的日期，把食物复制到 \(model.calendar.headerTitle(for: model.dietDate))。")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
            if model.copyDates.isEmpty {
                Text("今天之前还没有可复用的饮食计划。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
            } else {
                HStack(spacing: 8) {
                    Text("来源日期").font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
                    Menu {
                        ForEach(model.copyDates, id: \.self) { date in
                            Button(model.calendar.headerTitle(for: date)) {
                                model.selectCopySource(date)
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(model.copySourceDate.map { model.calendar.headerTitle(for: $0) } ?? "选择日期")
                                .font(.system(size: 12, weight: .medium))
                            Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Theme.inputBackground, in: RoundedRectangle(cornerRadius: 7))
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    Spacer()
                }
            }
            if model.copyPreview.isEmpty {
                if !model.copyDates.isEmpty {
                    Text("这个日期没有可复用的计划。")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.tertiaryText)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(model.copyPreview) { item in
                            HStack {
                                Text(item.mealType.text)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Theme.secondaryText)
                                    .frame(width: 34, alignment: .leading)
                                Text(item.food).font(.system(size: 13))
                                Spacer()
                                if item.servings > 1 {
                                    Text("×\(item.servings)")
                                        .font(.system(size: 11).monospacedDigit())
                                        .foregroundStyle(Theme.secondaryText)
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
            HStack {
                Spacer()
                Button("取消") { model.showCopyPreview = false }.buttonStyle(.plain)
                Button("确认复制") { model.confirmCopyPreview() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.copyPreview.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 420)
    }
}

private struct MealAddTarget: Equatable {
    let type: MealType
    let kind: MealKind
}

private struct MealCard: View {
    @EnvironmentObject private var model: AppModel
    let type: MealType
    @Binding var addTarget: MealAddTarget?
    @Binding var addFood: String
    @Binding var addServings: Int
    @State private var targetedKind: MealKind?

    private var activeKind: MealKind? {
        guard let addTarget, addTarget.type == type else { return nil }
        return addTarget.kind
    }

    private var planned: [MealEntry] {
        model.dietMeals.filter { $0.mealType == type && $0.kind == .planned }
    }

    private var actual: [MealEntry] {
        model.dietMeals.filter { $0.mealType == type && $0.kind == .actual }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(type.text).font(.system(size: 16, weight: .semibold))
                Spacer()
                Menu {
                    Button("添加计划") { beginAdd(.planned) }
                    Button("添加实际") { beginAdd(.actual) }
                } label: {
                    Label("添加", systemImage: "plus")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            HStack(alignment: .top, spacing: 14) {
                mealColumn(title: "计划", entries: planned, kind: .planned)
                Rectangle().fill(Theme.subtle).frame(width: 1)
                mealColumn(title: "实际", entries: actual, kind: .actual)
            }

            if let activeKind {
                HStack(spacing: 8) {
                    Text(activeKind.text)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                    TextField("吃了什么", text: $addFood)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                    servingsControl
                    Button("保存") {
                        let trimmed = addFood.trimmingCharacters(in: .whitespaces)
                        guard !trimmed.isEmpty else { return }
                        model.addMeal(mealType: type, kind: activeKind, food: trimmed,
                                      timeMinute: nil, servings: addServings)
                        finishAdd()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Button("取消") { finishAdd() }
                        .buttonStyle(.plain)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.inputBackground))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.subtle, lineWidth: 1))
    }

    private var servingsControl: some View {
        HStack(spacing: 4) {
            Button {
                addServings = max(1, addServings - 1)
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 9, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(addServings <= 1)
            .foregroundStyle(addServings <= 1 ? Theme.tertiaryText.opacity(0.45) : Theme.accent)
            .accessibilityLabel("减少份数")

            Text("\(addServings) 份")
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Color.primary)
                .frame(minWidth: 34)

            Button {
                addServings = min(99, addServings + 1)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 9, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(addServings >= 99)
            .foregroundStyle(addServings >= 99 ? Theme.tertiaryText.opacity(0.45) : Theme.accent)
            .accessibilityLabel("增加份数")
        }
        .padding(.horizontal, 5)
        .frame(height: 24)
        .background(Theme.inputBackground, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.subtle, lineWidth: 1))
    }

    private func beginAdd(_ kind: MealKind) {
        addTarget = MealAddTarget(type: type, kind: kind)
        addFood = ""
        addServings = 1
    }

    private func finishAdd() {
        addTarget = nil
        addFood = ""
        addServings = 1
    }

    private func mealColumn(title: String, entries: [MealEntry], kind: MealKind) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.tertiaryText)
                Spacer()
            }
            if entries.isEmpty {
                Text("未记录")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
                    .padding(.vertical, 2)
            } else {
                ForEach(entries) { entry in
                    HStack(spacing: 6) {
                        Text(entry.food)
                            .font(.system(size: 12))
                            .lineLimit(1)
                        Spacer()
                        Text("×\(entry.servings)")
                            .font(.system(size: 9, weight: .medium).monospacedDigit())
                            .foregroundStyle(Theme.tertiaryText)
                        if let time = model.calendar.timeText(minute: entry.timeMinute) {
                            Text(time).font(.system(size: 9).monospacedDigit())
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        Button {
                            model.deleteMeal(entry)
                        } label: {
                            Image(systemName: "xmark").font(.system(size: 8))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(targetedKind == kind ? Theme.accent.opacity(0.12) : Color.clear)
        }
        .overlay {
            if targetedKind == kind {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Theme.accent.opacity(0.55), lineWidth: 1)
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { items, _ in
            guard let name = items.first?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else { return false }
            model.addMeal(mealType: type, kind: kind, food: name, timeMinute: nil, servings: 1)
            return true
        } isTargeted: { targeted in
            if targeted {
                targetedKind = kind
            } else if targetedKind == kind {
                targetedKind = nil
            }
        }
    }
}

private struct FlowTags: View {
    let items: [String]
    var onDelete: ((String) -> Void)? = nil
    let onTap: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { item in
                HStack(spacing: 4) {
                    Button { onTap(item) } label: {
                        Text(item)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .draggable(item)
                    .help("点击填入当前添加栏，或拖到餐次")
                    if let onDelete {
                        Button { onDelete(item) } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(Theme.tertiaryText)
                                .frame(width: 14, height: 14)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("删除常用食物")
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.inputBackground))
                .overlay(Capsule().stroke(Theme.subtle, lineWidth: 1))
            }
        }
    }
}
