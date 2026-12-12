import SwiftUI

struct TodayView: View {
    @Bindable var model: TodayViewModel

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
                    if plan.scheduledTasks.isEmpty && plan.completedScheduledTasks.isEmpty
                        && plan.unscheduledTasks.isEmpty && plan.completedTasks.isEmpty {
                        VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
                            Label("Nothing planned", systemImage: "sun.max")
                                .font(FlowTypography.sectionTitle)
                                .foregroundStyle(FlowColors.primaryText)
                            Text("Your day is clear.")
                                .font(FlowTypography.body)
                                .foregroundStyle(FlowColors.secondaryText)
                        }
                    }
                    scheduleSection(plan)
                    taskSection(title: "To do", tasks: plan.unscheduledTasks, isCompleted: false)
                    taskSection(title: "Completed", tasks: plan.completedTasks, isCompleted: true)
                }
            }
            .padding(FlowSpacing.pageInset)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(FlowColors.background)
        .accessibilityIdentifier("today.screen")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
            Text("Today")
                .font(FlowTypography.screenTitle)
                .foregroundStyle(FlowColors.primaryText)
                .accessibilityAddTraits(.isHeader)
            if let date = model.dailyPlan?.date,
               let value = LocalPlanningDate.date(for: date, calendar: LocalPlanningDate.calendar()) {
                Text(value.formatted(date: .complete, time: .omitted))
                    .font(FlowTypography.body)
                    .foregroundStyle(FlowColors.secondaryText)
            }
        }
    }

    private func scheduleSection(_ plan: DailyPlan) -> some View {
        VStack(alignment: .leading, spacing: FlowSpacing.medium) {
            Text("Schedule")
                .font(FlowTypography.sectionTitle)
                .foregroundStyle(FlowColors.primaryText)
                .accessibilityAddTraits(.isHeader)
            DailyPlanTimeline(items: DailyPlanPresentation.timelineItems(from: plan)) { task in
                _Concurrency.Task { await model.toggleCompletion(for: task) }
            }
        }
    }

    @ViewBuilder
    private func taskSection(title: String, tasks: [Task], isCompleted: Bool) -> some View {
        if !tasks.isEmpty {
            VStack(alignment: .leading, spacing: FlowSpacing.small) {
                Text(title)
                    .font(FlowTypography.sectionTitle)
                    .foregroundStyle(FlowColors.primaryText)
                    .accessibilityAddTraits(.isHeader)
                ForEach(tasks, id: \.id) { task in
                    Button {
                        _Concurrency.Task { await model.toggleCompletion(for: task) }
                    } label: {
                        Label(task.title, systemImage: isCompleted ? "checkmark.circle.fill" : "circle")
                            .font(FlowTypography.body)
                            .strikethrough(isCompleted)
                            .foregroundStyle(isCompleted ? FlowColors.secondaryText : FlowColors.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isCompleted ? "Mark \(task.title) incomplete" : "Mark \(task.title) complete")
                    Divider()
                }
            }
        }
    }

    private func errorState(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Couldn't load today", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try again") { _Concurrency.Task { await model.load() } }
        }
    }
}
