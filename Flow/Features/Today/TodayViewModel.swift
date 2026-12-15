import Foundation
import Observation

@MainActor
@Observable
final class TodayViewModel {
    private let dailyPlanOperations: DailyPlanOperations
    private let taskOperations: TaskOperations
    private let projectOperations: ProjectOperations
    private let calendar = LocalPlanningDate.calendar()

    private(set) var dailyPlan: DailyPlan?
    private(set) var projects: [Project] = []
    private(set) var isLoading = false
    private(set) var isLoadingProjects = false
    private(set) var isSavingTask = false
    private(set) var errorMessage: String?
    private(set) var projectErrorMessage: String?
    private(set) var taskCreationErrorMessage: String?

    var timeSummary: TodayTimeSummary? {
        guard let dailyPlan else { return nil }
        return TodayTimeSummary.make(for: dailyPlan, calendar: calendar)
    }

    init(dependencies: FlowDependencies) {
        dailyPlanOperations = dependencies.dailyPlanOperations
        taskOperations = dependencies.taskOperations
        projectOperations = dependencies.projectOperations
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        do {
            guard let date = LocalPlanningDate.today(in: calendar) else {
                throw DailyPlanError.dateCannotBeResolved
            }
            dailyPlan = try await dailyPlanOperations.dailyPlan(for: date, calendar: calendar)
            await loadProjects()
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

    func loadProjects() async {
        isLoadingProjects = true
        projectErrorMessage = nil
        defer { isLoadingProjects = false }
        do {
            projects = try await projectOperations.projects()
        } catch {
            projectErrorMessage = error.localizedDescription
        }
    }

    func createTask(
        title: String,
        projectID: ProjectID?,
        dueDate: CalendarDate?,
        estimatedDuration: Duration?
    ) async -> Bool {
        guard let planningDate = dailyPlan?.date else {
            taskCreationErrorMessage = DailyPlanError.dateCannotBeResolved.localizedDescription
            return false
        }

        isSavingTask = true
        taskCreationErrorMessage = nil
        defer { isSavingTask = false }

        do {
            _ = try await taskOperations.createTask(
                title: title,
                projectID: projectID,
                planningDate: planningDate,
                dueDate: dueDate,
                estimatedDuration: estimatedDuration
            )
            await load()
            return true
        } catch {
            taskCreationErrorMessage = error.localizedDescription
            return false
        }
    }
}

struct TodayTimeSummary: Equatable {
    let planned: TimeInterval
    let leftOpen: TimeInterval
    let day: TimeInterval

    var plannedFraction: Double {
        guard day > 0 else { return 0 }
        return planned / day
    }

    static func make(for dailyPlan: DailyPlan, calendar: Calendar) -> Self? {
        guard let date = LocalPlanningDate.date(for: dailyPlan.date, calendar: calendar),
              let day = calendar.dateInterval(of: .day, for: date)
        else {
            return nil
        }

        let dayDuration = day.duration
        let leftOpen = dailyPlan.freeIntervals.reduce(0) { partial, interval in
            partial + interval.end.timeIntervalSince(interval.start)
        }
        let boundedOpenDuration = min(leftOpen, dayDuration)
        return Self(
            planned: max(0, dayDuration - boundedOpenDuration),
            leftOpen: boundedOpenDuration,
            day: dayDuration
        )
    }
}
