import SwiftUI

struct TodayView: View {
    @Bindable var model: TodayViewModel
    let onSettings: () -> Void
    @State private var isAddTaskPresented = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FlowSpacing.large) {
                header

                if model.isLoading && model.dailyPlan == nil {
                    ProgressView("Loading today")
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                if let errorMessage = model.errorMessage {
                    errorState(errorMessage)
                }

                if let plan = model.dailyPlan {
                    daySection(plan)
                    taskSection(plan)
                    completedSection(plan)
                }
            }
            .padding(.horizontal, FlowSpacing.pageInset)
            .padding(.top, FlowSpacing.medium)
            .padding(.bottom, FlowSpacing.large)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(FlowColors.background)
        .sheet(isPresented: $isAddTaskPresented) {
            AddTaskSheet(model: model)
        }
        .accessibilityIdentifier("today.screen")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: FlowSpacing.small) {
            VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
                Text("Today")
                    .font(FlowTypography.screenTitle)
                    .foregroundStyle(FlowColors.primaryText)
                    .accessibilityAddTraits(.isHeader)

                if let date = model.dailyPlan?.date,
                   let value = LocalPlanningDate.date(for: date, calendar: LocalPlanningDate.calendar()) {
                    Text(value.formatted(date: .complete, time: .omitted))
                        .font(FlowTypography.bodySecondary)
                        .foregroundStyle(FlowColors.secondaryText)
                }
            }

            Spacer(minLength: 0)

            Button(action: onSettings) {
                Image("Settings")
                    .resizable()
                    .renderingMode(.template)
                    .scaledToFit()
                    .frame(width: 24, height: 24)
                    .foregroundStyle(FlowColors.secondaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
    }

    private func daySection(_ plan: DailyPlan) -> some View {
        VStack(alignment: .leading, spacing: FlowSpacing.small) {
            Text("YOUR DAY")
                .font(FlowTypography.captionSmall)
                .foregroundStyle(FlowColors.secondaryText)
                .tracking(0.6)
                .accessibilityAddTraits(.isHeader)

            FlowCard {
                VStack(alignment: .leading, spacing: FlowSpacing.medium) {
                    if let summary = model.timeSummary {
                        VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
                            Text("\(durationText(summary.planned)) planned")
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(FlowColors.primaryText)

                            Text("\(durationText(summary.leftOpen)) left open")
                                .font(FlowTypography.caption)
                                .foregroundStyle(FlowColors.secondaryText)

                            progressBar(fraction: summary.plannedFraction)
                        }
                    }

                    if !upcomingBlocks(for: plan).isEmpty {
                        Rectangle()
                            .fill(FlowColors.separator)
                            .frame(height: 1)

                        VStack(spacing: FlowSpacing.mediumLarge) {
                            ForEach(Array(upcomingBlocks(for: plan).enumerated()), id: \.offset) { _, item in
                                schedulePreviewRow(task: item.task, block: item.block)
                            }
                        }
                    } else {
                        Rectangle()
                            .fill(FlowColors.separator)
                            .frame(height: 1)

                        Text("No scheduled tasks")
                            .font(FlowTypography.caption)
                            .foregroundStyle(FlowColors.secondaryText)
                    }
                }
            }
        }
    }

    private func progressBar(fraction: Double) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(FlowColors.sageSubtle)
                Capsule()
                    .fill(FlowColors.sage)
                    .frame(width: geometry.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 4)
        .accessibilityLabel("Day time planned")
        .accessibilityValue("\(Int(min(max(fraction, 0), 1) * 100)) percent")
    }

    private func schedulePreviewRow(task: Task, block: DailyPlan.VisibleTimeBlock) -> some View {
        HStack(spacing: FlowSpacing.smallMedium) {
            Text(block.visibleInterval.start.formatted(date: .omitted, time: .shortened))
                .font(FlowTypography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(FlowColors.secondaryText)
                .frame(width: 44, alignment: .leading)

            Text(task.title)
                .font(FlowTypography.labelMedium)
                .foregroundStyle(FlowColors.primaryText)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(durationText(block.visibleInterval.end.timeIntervalSince(block.visibleInterval.start)))
                .font(FlowTypography.caption)
                .foregroundStyle(FlowColors.secondaryText)
                .lineLimit(1)
        }
    }

    private func taskSection(_ plan: DailyPlan) -> some View {
        let tasks = (plan.scheduledTasks.map(\.task) + plan.unscheduledTasks)
            .sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }

        return VStack(alignment: .leading, spacing: FlowSpacing.small) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today's tasks")
                    .font(FlowTypography.sectionTitle)
                    .foregroundStyle(FlowColors.primaryText)
                    .accessibilityAddTraits(.isHeader)

                Spacer()

                Text("\(tasks.count)")
                    .font(FlowTypography.caption)
                    .foregroundStyle(FlowColors.secondaryText)
            }

            if tasks.isEmpty {
                VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
                    Text("No tasks yet")
                        .font(FlowTypography.sectionTitle)
                        .foregroundStyle(FlowColors.primaryText)
                    Text("Add a task to start planning your day.")
                        .font(FlowTypography.caption)
                        .foregroundStyle(FlowColors.secondaryText)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(tasks, id: \.id) { task in
                        FlowTaskRow(task: task, detail: taskDetail(for: task)) {
                            _Concurrency.Task { await model.toggleCompletion(for: task) }
                        }
                        Rectangle()
                            .fill(FlowColors.separator)
                            .frame(height: 1)
                    }
                }
            }

            addTaskButton
        }
    }

    private var addTaskButton: some View {
        Button { isAddTaskPresented = true } label: {
            HStack(spacing: FlowSpacing.small) {
                Text("+")
                    .font(.system(size: 24, weight: .regular))
                    .frame(width: 24, height: 32)
                Text("Add task")
                    .font(FlowTypography.bodySecondary)
                Spacer()
            }
            .foregroundStyle(FlowColors.sage)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today.addTask")
    }

    @ViewBuilder
    private func completedSection(_ plan: DailyPlan) -> some View {
        let tasks = (plan.completedScheduledTasks.map(\.task) + plan.completedTasks)
            .sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }

        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: FlowSpacing.small) {
                Text("Completed")
                    .font(FlowTypography.sectionTitle)
                    .foregroundStyle(FlowColors.primaryText)
                    .accessibilityAddTraits(.isHeader)

                VStack(spacing: 0) {
                    ForEach(tasks, id: \.id) { task in
                        FlowTaskRow(task: task, detail: nil) {
                            _Concurrency.Task { await model.toggleCompletion(for: task) }
                        }
                        Rectangle()
                            .fill(FlowColors.separator)
                            .frame(height: 1)
                    }
                }
            }
        }
    }

    private func upcomingBlocks(for plan: DailyPlan) -> [(task: Task, block: DailyPlan.VisibleTimeBlock)] {
        Array(
            plan.scheduledTasks
                .flatMap { scheduledTask in
                    scheduledTask.timeBlocks.map { (task: scheduledTask.task, block: $0) }
                }
                .sorted { $0.block.visibleInterval.start < $1.block.visibleInterval.start }
                .prefix(2)
        )
    }

    private func durationText(_ interval: TimeInterval) -> String {
        let minutes = max(0, Int(interval / 60))
        let hours = minutes / 60
        let remainingMinutes = minutes % 60

        if hours == 0 { return "\(remainingMinutes)m" }
        if remainingMinutes == 0 { return "\(hours)h" }
        return "\(hours)h \(remainingMinutes)m"
    }

    private func errorState(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Couldn't load today", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try again") { _Concurrency.Task { await model.load() } }
        }
        .foregroundStyle(FlowColors.primaryText)
    }
}

private extension TodayView {
    func taskDetail(for task: Task) -> String? {
        var details: [String] = []
        if let projectID = task.projectID,
           let project = model.projects.first(where: { $0.id == projectID }) {
            details.append(project.name)
        }
        if let estimatedDuration = task.estimatedDuration {
            let minutes = Int(estimatedDuration.components.seconds / 60)
            let hours = minutes / 60
            let remainingMinutes = abs(minutes % 60)
            if hours == 0 {
                details.append("\(minutes) min")
            } else if remainingMinutes == 0 {
                details.append("\(hours) hr")
            } else {
                details.append("\(hours) hr \(remainingMinutes) min")
            }
        }
        return details.isEmpty ? nil : details.joined(separator: " · ")
    }
}
