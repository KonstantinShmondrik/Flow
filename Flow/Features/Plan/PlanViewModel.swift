import Foundation
import Observation

@MainActor
@Observable
final class PlanViewModel {
    private let dailyPlanOperations: DailyPlanOperations
    private let planningOperations: PlanningOperations
    private let taskOperations: TaskOperations
    private let calendar = LocalPlanningDate.calendar()

    private(set) var selectedDate: CalendarDate?
    private(set) var dailyPlan: DailyPlan?
    private(set) var proposalReview: PlanProposalReview?
    private(set) var proposalTasks: [TaskID: Task] = [:]
    private(set) var isLoading = false
    private(set) var isGeneratingProposal = false
    private(set) var isAcceptingProposal = false
    private(set) var errorMessage: String?

    init(dependencies: FlowDependencies, initialDate: CalendarDate? = nil) {
        dailyPlanOperations = dependencies.dailyPlanOperations
        planningOperations = dependencies.planningOperations
        taskOperations = dependencies.taskOperations
        selectedDate = initialDate ?? LocalPlanningDate.today(in: calendar)
    }

    func load() async {
        guard let selectedDate else {
            errorMessage = DailyPlanError.dateCannotBeResolved.localizedDescription
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            dailyPlan = try await dailyPlanOperations.dailyPlan(for: selectedDate, calendar: calendar)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func moveDate(by days: Int) async {
        guard let selectedDate,
              let nextDate = LocalPlanningDate.addingDays(days, to: selectedDate, calendar: calendar)
        else {
            errorMessage = DailyPlanError.dateCannotBeResolved.localizedDescription
            return
        }
        self.selectedDate = nextDate
        dailyPlan = nil
        proposalReview = nil
        proposalTasks = [:]
        await load()
    }

    func generateProposal() async {
        guard let selectedDate else { return }
        isGeneratingProposal = true
        errorMessage = nil
        do {
            let review = try await planningOperations.generateProposal(for: selectedDate, calendar: calendar)
            let taskIDs = Set(review.proposal.newTimeBlocks.map(\.taskID)
                + review.proposal.movedTimeBlocks.map(\.taskID)
                + review.proposal.unscheduledTasks.map(\.taskID))
            let tasks = try await taskOperations.tasks()
            proposalTasks = Dictionary(
                uniqueKeysWithValues: tasks.filter { taskIDs.contains($0.id) }.map { ($0.id, $0) }
            )
            proposalReview = review
        } catch {
            errorMessage = error.localizedDescription
        }
        isGeneratingProposal = false
    }

    func acceptProposal() async {
        guard let proposalReview else { return }
        isAcceptingProposal = true
        errorMessage = nil
        do {
            try await planningOperations.acceptProposal(proposalReview)
            self.proposalReview = nil
            proposalTasks = [:]
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
        isAcceptingProposal = false
    }

    func rejectProposal() {
        proposalReview = nil
        proposalTasks = [:]
        errorMessage = nil
    }

    func toggleCompletion(for task: Task) async {
        do {
            try await taskOperations.setCompletion(of: task.id, to: !task.isCompleted)
            proposalReview = nil
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    var title: String {
        guard let selectedDate, let date = LocalPlanningDate.date(for: selectedDate, calendar: calendar) else {
            return "Plan"
        }
        return date.formatted(date: .complete, time: .omitted)
    }

    var timelineItems: [DailyPlanTimelineItem] {
        guard let dailyPlan else { return [] }
        return DailyPlanPresentation.timelineItems(from: dailyPlan)
    }

    func title(forReplacedBlock blockID: TimeBlockID) -> String? {
        let scheduled = (dailyPlan?.scheduledTasks ?? []) + (dailyPlan?.completedScheduledTasks ?? [])
        return scheduled.first { item in
            item.timeBlocks.contains { $0.timeBlock.id == blockID }
        }?.task.title
    }
}
