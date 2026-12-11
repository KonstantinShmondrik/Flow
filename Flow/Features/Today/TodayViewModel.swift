import Foundation
import Observation

@MainActor
@Observable
final class TodayViewModel {
    private let dailyPlanOperations: DailyPlanOperations
    private let taskOperations: TaskOperations

    private(set) var dailyPlan: DailyPlan?
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    init(dependencies: FlowDependencies) {
        dailyPlanOperations = dependencies.dailyPlanOperations
        taskOperations = dependencies.taskOperations
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        let calendar = LocalPlanningDate.calendar()
        do {
            guard let date = LocalPlanningDate.today(in: calendar) else {
                throw DailyPlanError.dateCannotBeResolved
            }
            dailyPlan = try await dailyPlanOperations.dailyPlan(for: date, calendar: calendar)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func toggleCompletion(for task: Task) async {
        do {
            try await taskOperations.setCompletion(of: task.id, to: !task.isCompleted)
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
