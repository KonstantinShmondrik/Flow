import SwiftUI

struct DailyPlanTimelineItem: Identifiable {
    enum Content {
        case task(Task, DailyPlan.VisibleTimeBlock)
        case free(ScheduledInterval)
    }

    let id: String
    let start: Date
    let content: Content
}

enum DailyPlanPresentation {
    static func timelineItems(from plan: DailyPlan) -> [DailyPlanTimelineItem] {
        let taskItems = (plan.scheduledTasks + plan.completedScheduledTasks).flatMap { scheduledTask in
            scheduledTask.timeBlocks.map { block in
                DailyPlanTimelineItem(
                    id: "block-\(block.timeBlock.id.rawValue.uuidString)",
                    start: block.visibleInterval.start,
                    content: .task(scheduledTask.task, block)
                )
            }
        }
        let freeItems = plan.freeIntervals.map { interval in
            DailyPlanTimelineItem(
                id: "free-\(interval.start.timeIntervalSince1970)",
                start: interval.start,
                content: .free(interval)
            )
        }
        return (taskItems + freeItems).sorted { $0.start < $1.start }
    }
}

struct DailyPlanTimeline: View {
    let items: [DailyPlanTimelineItem]
    var onToggleCompletion: ((Task) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: FlowSpacing.small) {
            ForEach(items) { item in
                switch item.content {
                case let .task(task, block):
                    HStack(alignment: .top, spacing: FlowSpacing.medium) {
                        Text(block.visibleInterval.start.formatted(date: .omitted, time: .shortened))
                            .font(FlowTypography.caption.monospacedDigit())
                            .foregroundStyle(FlowColors.secondaryText)
                            .frame(width: 64, alignment: .leading)

                        Button {
                            onToggleCompletion?(task)
                        } label: {
                            HStack(alignment: .top, spacing: FlowSpacing.small) {
                                completionIcon(for: task)
                                    .frame(width: 20, height: 20)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
                                    Text(task.title)
                                        .font(FlowTypography.body.weight(.medium))
                                        .strikethrough(task.isCompleted)
                                    Text(block.visibleInterval.end.formatted(date: .omitted, time: .shortened))
                                        .font(FlowTypography.caption)
                                        .foregroundStyle(FlowColors.secondaryText)
                                }
                            }
                            .foregroundStyle(task.isCompleted ? FlowColors.secondaryText : FlowColors.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(onToggleCompletion == nil)
                        .accessibilityLabel(
                            task.isCompleted ? "Mark \(task.title) incomplete" : "Mark \(task.title) complete"
                        )
                    }
                case let .free(interval):
                    HStack(spacing: FlowSpacing.medium) {
                        if items.count == 1 {
                            Text("All day")
                                .font(FlowTypography.caption.monospacedDigit())
                                .foregroundStyle(FlowColors.secondaryText)
                                .frame(width: 64, alignment: .leading)
                            Label("Free all day", systemImage: "sparkle")
                                .font(FlowTypography.caption)
                                .foregroundStyle(FlowColors.secondaryText)
                        } else {
                            Text(interval.start.formatted(date: .omitted, time: .shortened))
                                .font(FlowTypography.caption.monospacedDigit())
                                .foregroundStyle(FlowColors.secondaryText)
                                .frame(width: 64, alignment: .leading)
                            Label {
                                Text("Free until \(interval.end.formatted(date: .omitted, time: .shortened))")
                            } icon: {
                                Image(systemName: "sparkle")
                            }
                            .font(FlowTypography.caption)
                            .foregroundStyle(FlowColors.secondaryText)
                        }
                    }
                }
                Rectangle()
                    .fill(FlowColors.separator)
                    .frame(height: 1)
            }
        }
    }

    @ViewBuilder
    private func completionIcon(for task: Task) -> some View {
        if task.isCompleted {
            Image(systemName: "checkmark.circle")
                .foregroundStyle(FlowColors.sage)
        } else {
            Image("CompletionControl")
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .foregroundStyle(FlowColors.secondaryText)
        }
    }
}
