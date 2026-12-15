import SwiftUI

struct PlanView: View {
    @Bindable var model: PlanViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FlowSpacing.large) {
                header
                if model.isLoading && model.dailyPlan == nil {
                    ProgressView("Loading plan")
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                if let errorMessage = model.errorMessage {
                    errorState(errorMessage)
                }
                if let plan = model.dailyPlan {
                    proposalSection
                    if plan.scheduledTasks.isEmpty && plan.completedScheduledTasks.isEmpty
                        && plan.unscheduledTasks.isEmpty && plan.completedTasks.isEmpty {
                        Label("No tasks for this day · The day is open for planning.", systemImage: "calendar")
                            .font(FlowTypography.body)
                            .foregroundStyle(FlowColors.secondaryText)
                    }
                    if model.timelineItems.isEmpty {
                        ContentUnavailableView(
                            "No scheduled time",
                            systemImage: "calendar",
                            description: Text("This day has no tasks or commitments yet.")
                        )
                    } else {
                        VStack(alignment: .leading, spacing: FlowSpacing.medium) {
                            Text("Timeline")
                                .font(FlowTypography.sectionTitle)
                                .foregroundStyle(FlowColors.primaryText)
                                .accessibilityAddTraits(.isHeader)
                            DailyPlanTimeline(items: model.timelineItems) { task in
                                _Concurrency.Task { await model.toggleCompletion(for: task) }
                            }
                        }
                    }
                    if !plan.unscheduledTasks.isEmpty {
                        VStack(alignment: .leading, spacing: FlowSpacing.small) {
                            Text("Unscheduled")
                                .font(FlowTypography.sectionTitle)
                                .foregroundStyle(FlowColors.primaryText)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(plan.unscheduledTasks, id: \.id) { task in
                                FlowTaskRow(task: task, detail: nil) {
                                    _Concurrency.Task { await model.toggleCompletion(for: task) }
                                }
                            }
                        }
                    }
                }
            }
            .padding(FlowSpacing.pageInset)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(FlowColors.background)
        .accessibilityIdentifier("plan.screen")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: FlowSpacing.medium) {
            Text("Plan")
                .font(FlowTypography.screenTitle)
                .foregroundStyle(FlowColors.primaryText)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button {
                    _Concurrency.Task { await model.moveDate(by: -1) }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel("Previous day")
                Spacer()
                Text(model.title)
                    .font(FlowTypography.body.weight(.medium))
                    .foregroundStyle(FlowColors.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    _Concurrency.Task { await model.moveDate(by: 1) }
                } label: {
                    Image(systemName: "chevron.right")
                }
                .accessibilityLabel("Next day")
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var proposalSection: some View {
        if let review = model.proposalReview {
            FlowCard {
                VStack(alignment: .leading, spacing: FlowSpacing.medium) {
                    Text("Plan proposal")
                        .font(FlowTypography.sectionTitle)
                        .foregroundStyle(FlowColors.primaryText)
                        .accessibilityAddTraits(.isHeader)
                    Text("Review the suggested changes before applying them.")
                        .font(FlowTypography.bodySecondary)
                        .foregroundStyle(FlowColors.secondaryText)

                    ForEach(Array(review.proposal.newTimeBlocks.enumerated()), id: \.offset) { _, block in
                        proposalRow(
                            title: model.proposalTasks[block.taskID]?.title ?? "Task",
                            detail: "New · \(timeRange(block.interval))"
                        )
                    }
                    ForEach(Array(review.proposal.movedTimeBlocks.enumerated()), id: \.offset) { _, block in
                        proposalRow(
                            title: model.proposalTasks[block.taskID]?.title ?? "Task",
                            detail: "Moved · \(timeRange(block.originalInterval)) → "
                                + timeRange(block.proposedInterval)
                        )
                    }
                    ForEach(Array(review.proposal.unscheduledTasks.enumerated()), id: \.offset) { _, item in
                        proposalRow(
                            title: model.proposalTasks[item.taskID]?.title ?? "Task",
                            detail: "Unscheduled · \(reasonText(item.reason))"
                        )
                    }
                    if !review.proposal.replacedTimeBlocks.isEmpty {
                        ForEach(review.proposal.replacedTimeBlocks, id: \.self) { blockID in
                            proposalRow(
                                title: model.title(forReplacedBlock: blockID) ?? "Scheduled task",
                                detail: "Existing block replaced"
                            )
                        }
                    }
                    if !review.proposal.originalConflicts.isEmpty {
                        Label(
                            "\(review.proposal.originalConflicts.count) conflict(s) in the current schedule",
                            systemImage: "exclamationmark.triangle"
                        )
                            .font(FlowTypography.caption)
                            .foregroundStyle(FlowColors.secondaryText)
                    }
                    if !review.proposal.remainingConflicts.isEmpty {
                        Label(
                            "The proposal still contains \(review.proposal.remainingConflicts.count) conflict(s).",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                            .font(FlowTypography.bodySecondary)
                            .foregroundStyle(FlowColors.secondaryText)
                    }

                    HStack {
                        Button("Reject") { model.rejectProposal() }
                            .buttonStyle(.bordered)
                        Button {
                            _Concurrency.Task { await model.acceptProposal() }
                        } label: {
                            if model.isAcceptingProposal {
                                ProgressView()
                            } else {
                                Text("Accept plan")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.isAcceptingProposal || !review.proposal.remainingConflicts.isEmpty)
                    }
                }
            }
        } else {
            Button {
                _Concurrency.Task { await model.generateProposal() }
            } label: {
                if model.isGeneratingProposal {
                    ProgressView("Preparing proposal")
                } else {
                    Label("Create plan proposal", systemImage: "sparkles")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isGeneratingProposal)
        }
    }

    private func proposalRow(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
            Text(title)
                .font(FlowTypography.labelMedium)
                .foregroundStyle(FlowColors.primaryText)
            Text(detail)
                .font(FlowTypography.caption)
                .foregroundStyle(FlowColors.secondaryText)
        }
    }

    private func timeRange(_ interval: ScheduledInterval) -> String {
        let start = interval.start.formatted(date: .omitted, time: .shortened)
        let end = interval.end.formatted(date: .omitted, time: .shortened)
        return "\(start)–\(end)"
    }

    private func reasonText(_ reason: UnscheduledReason) -> String {
        switch reason {
        case .missingEstimatedDuration: "Duration not set"
        case .invalidEstimatedDuration: "Duration is invalid"
        case .insufficientAvailableTime: "Not enough free time"
        case .deadlineCannotBeMet: "Deadline cannot be met"
        case .existingBlockCrossesPlanningPeriod: "Existing block crosses the day boundary"
        }
    }

    private func errorState(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Couldn't load plan", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Try again") { _Concurrency.Task { await model.load() } }
        }
    }
}
