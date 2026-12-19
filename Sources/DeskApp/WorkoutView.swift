import DayCore
import SwiftUI

struct WorkoutView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showAddPlan = false
    @State private var showAddWeight = false
    @State private var newWeight = ""
    @State private var templateName = ""
    @State private var templateSource: WorkoutPlan?
    @State private var showTemplateName = false

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    MonthCalendarView(monthAnchor: model.workoutDate,
                                      selected: model.workoutDate,
                                      today: model.today,
                                      calendar: model.calendar,
                                      marks: CalendarMarks.workouts(model.workoutCalendarPlans),
                                      onSelect: { model.setWorkoutDate($0) },
                                      onMonth: { offset in
                                          let start = model.calendar.startOfMonth(containing: model.workoutDate)
                                          model.setWorkoutDate(start.adding(months: offset, calendar: model.calendar))
                                      })
                    if model.workoutPlans.isEmpty {
                        EmptyState(symbol: "dumbbell",
                                   title: "今天还没有训练安排",
                                   message: "添加一个训练，或从模板开始。")
                            .padding(.top, 30)
                    } else {
                        ForEach(model.workoutPlans) { plan in
                            WorkoutPlanCard(plan: plan,
                                            onTemplate: { templateSource = plan; showTemplateName = true })
                        }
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
            rail
        }
        .sheet(isPresented: $showAddPlan) { addPlanSheet }
        .sheet(isPresented: $showTemplateName) { templateSheet }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("健身计划")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-0.5)
                Spacer()
                Button { showAddPlan = true } label: {
                    Label("添加训练", systemImage: "plus")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            DateStepper(date: model.workoutDate, calendar: model.calendar,
                        today: model.today,
                        onPrevious: { model.setWorkoutDate(model.workoutDate.adding(days: -1, calendar: model.calendar)) },
                        onNext: { model.setWorkoutDate(model.workoutDate.adding(days: 1, calendar: model.calendar)) },
                        onToday: { model.setWorkoutDate(model.today) })
        }
    }

    private var rail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                weightSection
                templateSection
            }
            .padding(.horizontal, 24)
            .padding(.top, 32)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .frame(width: 296)
        .background(Theme.railBackground)
    }

    private var weightSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("体重记录").font(.system(size: 17, weight: .semibold))
                Spacer()
                Button { showAddWeight.toggle() } label: {
                    Image(systemName: "plus").font(.system(size: 12))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .buttonStyle(.plain)
            }
            if let latest = model.bodyWeights.last {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(String(format: "%.1f", latest.kg))
                        .font(.system(size: 28, weight: .semibold).monospacedDigit())
                    Text("kg").font(.system(size: 12)).foregroundStyle(Theme.secondaryText)
                    Spacer()
                    Text(latest.date.chineseShort)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiaryText)
                }
            } else {
                Text("还没有记录，按天记下变化。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
            }
            if showAddWeight {
                HStack(spacing: 8) {
                    TextField("例如 62.4", text: $newWeight)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 100)
                    Button("记录") {
                        if let value = Double(newWeight), value > 0 {
                            model.saveBodyWeight(kg: value, date: model.workoutDate)
                            newWeight = ""
                            showAddWeight = false
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            if !model.bodyWeights.isEmpty {
                VStack(spacing: 0) {
                    ForEach(model.bodyWeights.suffix(6).reversed()) { entry in
                        HStack {
                            Text(entry.date.chineseShort).font(.system(size: 12))
                            Spacer()
                            Text(String(format: "%.1f kg", entry.kg))
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                            Button {
                                model.deleteBodyWeight(entry)
                            } label: {
                                Image(systemName: "trash").font(.system(size: 10))
                                    .foregroundStyle(Theme.tertiaryText)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 7)
                        RowDivider()
                    }
                }
            }
        }
    }

    private var templateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("训练模板").font(.system(size: 17, weight: .semibold))
            if model.workoutTemplates.isEmpty {
                Text("把练过的动作存成模板，下次直接复用。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
            } else {
                ForEach(model.workoutTemplates) { template in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(template.name).font(.system(size: 13, weight: .medium))
                            Text("\(template.exercises.count) 个动作 · \(template.exercises.reduce(0) { $0 + $1.sets.count }) 组")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        Spacer()
                        Menu {
                            Button("用此模板添加训练") {
                                model.createWorkoutPlan(name: template.name, date: model.workoutDate,
                                                        startMinute: nil, endMinute: nil,
                                                        templateID: template.id)
                            }
                            Button("删除模板", role: .destructive) { model.deleteTemplate(template) }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.tertiaryText)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }

    private var addPlanSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("添加训练").font(.system(size: 17, weight: .semibold))
            Text("会同时在今日计划里创建同名任务，时间也保持一致。")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondaryText)
            AddPlanForm { name, start, end, template in
                model.createWorkoutPlan(name: name, date: model.workoutDate,
                                        startMinute: start, endMinute: end, templateID: template)
                showAddPlan = false
            } onCancel: {
                showAddPlan = false
            }
        }
        .padding(24)
        .frame(width: 420)
        .onAppear { model.workoutDate = model.workoutDate }
    }

    private var templateSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("保存为模板").font(.system(size: 17, weight: .semibold))
            Text("只保存动作与组数，不保存完成状态。")
                .font(.system(size: 11)).foregroundStyle(Theme.secondaryText)
            TextField("模板名称", text: $templateName)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("取消") { showTemplateName = false }.buttonStyle(.plain)
                Button("保存") {
                    let name = templateName.trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty, let plan = templateSource {
                        model.saveTemplate(name: name, from: plan.id)
                        templateName = ""
                        showTemplateName = false
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(24)
        .frame(width: 380)
    }
}

private struct AddPlanForm: View {
    @EnvironmentObject private var model: AppModel
    @State private var name = ""
    @State private var start = ""
    @State private var end = ""
    @State private var template: String?
    let onSave: (String, Int?, Int?, String?) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("训练名称，例如 上肢训练", text: $name)
                .textFieldStyle(.roundedBorder)
            HStack {
                TextField("开始 09:00", text: $start).textFieldStyle(.roundedBorder)
                TextField("结束 10:00", text: $end).textFieldStyle(.roundedBorder)
            }
            Picker("模板", selection: $template) {
                Text("不使用模板").tag(String?.none)
                ForEach(model.workoutTemplates) { item in
                    Text(item.name).tag(Optional(item.id))
                }
            }
            .labelsHidden()
            HStack {
                Spacer()
                Button("取消", action: onCancel).buttonStyle(.plain)
                Button("添加") {
                    let trimmed = name.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { return }
                    onSave(trimmed, parseTime(start), parseTime(end), template)
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private func parseTime(_ text: String) -> Int? {
        let parts = text.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0..<24).contains(h), (0..<60).contains(m) else { return nil }
        return h * 60 + m
    }
}

private struct WorkoutPlanCard: View {
    @EnvironmentObject private var model: AppModel
    let plan: WorkoutPlan
    let onTemplate: () -> Void
    @State private var newExercise = ""
    @State private var confirmRemove = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(plan.name).font(.system(size: 19, weight: .semibold))
                    HStack(spacing: 8) {
                        let time = model.calendar.timeRangeText(start: plan.startMinute, end: plan.endMinute)
                        if let time { Text(time).font(.system(size: 11).monospacedDigit()) }
                        Text(plan.status.text)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(plan.status == .completed ? Theme.green : Theme.secondaryText)
                        Text("\(plan.completedSetCount)/\(plan.plannedSetCount) 组")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
                Menu {
                    Button("保存为模板", action: onTemplate)
                    if plan.taskID != nil {
                        Button("在今日计划中打开") {
                            if let task = model.task(id: plan.taskID!) { model.openTask(task) }
                        }
                    }
                    Divider()
                    Button("移除训练安排", role: .destructive) { confirmRemove = true }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            ForEach(plan.exercises.sorted { $0.sortOrder < $1.sortOrder }) { exercise in
                ExerciseBlock(exercise: exercise)
                RowDivider()
            }

            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 11)).foregroundStyle(Theme.tertiaryText)
                TextField("添加动作，例如 卧推", text: $newExercise)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit(addExercise)
                Button("添加", action: addExercise)
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }

            HStack {
                Spacer()
                if plan.status != .completed {
                    Button("结束并保存") { model.finishWorkout(planID: plan.id) }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    Label("已完成训练", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.green)
                }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 13).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.subtle, lineWidth: 1))
        .confirmationDialog("移除这个训练安排？", isPresented: $confirmRemove) {
            Button("移除，并说明影响", role: .destructive) { model.removeWorkoutPlan(id: plan.id) }
            Button("取消", role: .cancel) {}
        } message: {
            Text("训练与关联任务会一起移除，已完成的历史组数与记录会保留。")
        }
    }

    private func addExercise() {
        let trimmed = newExercise.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        model.addExercise(planID: plan.id, name: trimmed)
        newExercise = ""
    }
}

private struct ExerciseBlock: View {
    @EnvironmentObject private var model: AppModel
    let exercise: WorkoutExercise
    @State private var showAddSet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(exercise.name).font(.system(size: 13, weight: .semibold))
                Spacer()
                Button {
                    showAddSet.toggle()
                } label: {
                    Label("加一组", systemImage: "plus")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                Menu {
                    Button("删除动作", role: .destructive) { model.deleteExercise(id: exercise.id) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            ForEach(exercise.sets.sorted { $0.sortOrder < $1.sortOrder }) { set in
                SetRow(set: set, canDelete: exercise.sets.count > 1)
            }
            if showAddSet {
                Button("添加一组空记录（重量与次数可稍后填）") {
                    model.addSet(exerciseID: exercise.id, weight: nil, reps: nil)
                    showAddSet = false
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(Theme.accent)
            }
        }
    }
}

private struct SetRow: View {
    @EnvironmentObject private var model: AppModel
    let set: WorkoutSet
    let canDelete: Bool
    @State private var weightText = ""
    @State private var repsText = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Button {
                model.setSetDone(set, done: !set.isDone)
            } label: {
                Image(systemName: set.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(set.isDone ? Theme.green : Theme.tertiaryText)
            }
            .buttonStyle(.plain)

            TextField("重量", text: $weightText)
                .textFieldStyle(.plain)
                .font(.system(size: 11).monospacedDigit())
                .frame(width: 50)
                .multilineTextAlignment(.trailing)
                .onSubmit(commit)
            Text("kg").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
            TextField("次数", text: $repsText)
                .textFieldStyle(.plain)
                .font(.system(size: 11).monospacedDigit())
                .frame(width: 38)
                .multilineTextAlignment(.trailing)
                .onSubmit(commit)
            Text("次").font(.system(size: 10)).foregroundStyle(Theme.tertiaryText)
            Spacer()
            if canDelete {
                Button {
                    model.deleteSet(set)
                } label: {
                    Image(systemName: "xmark").font(.system(size: 9))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .buttonStyle(.plain)
                .help("删除这一组")
            }
        }
        .padding(.vertical, 3)
        .onAppear {
            weightText = set.weightKg.map { String(format: "%g", $0) } ?? ""
            repsText = set.reps.map(String.init) ?? ""
        }
    }

    private func commit() {
        let weight = Double(weightText.trimmingCharacters(in: .whitespaces))
        let reps = Int(repsText.trimmingCharacters(in: .whitespaces))
        model.updateSet(id: set.id, weight: weight, reps: reps)
    }
}
