import Foundation

struct DailyPlan: Equatable, Sendable {
    let date: CalendarDate
    let scheduledTasks: [ScheduledTask]
    let unscheduledTasks: [Task]
    let completedTasks: [Task]

    struct ScheduledTask: Equatable, Sendable {
        let task: Task
        let timeBlocks: [TimeBlock]
    }
}

enum DailyPlanError: Error, Equatable, Sendable {
    case calendarMustBeGregorian
    case dateCannotBeResolved
}

struct DailyPlanOperations: Sendable {
    private let repository: any TaskRepository

    init(repository: any TaskRepository) {
        self.repository = repository
    }

    func dailyPlan(for date: CalendarDate, calendar: Calendar) async throws -> DailyPlan {
        guard calendar.identifier == .gregorian else {
            throw DailyPlanError.calendarMustBeGregorian
        }
        guard let dayStart = calendar.date(from: DateComponents(
            year: date.year,
            month: date.month,
            day: date.day
        )), let day = calendar.dateInterval(of: .day, for: dayStart) else {
            throw DailyPlanError.dateCannotBeResolved
        }

        var scheduledTasks: [DailyPlan.ScheduledTask] = []
        var unscheduledTasks: [Task] = []
        var completedTasks: [Task] = []

        for task in try await repository.tasks() {
            let dayTimeBlocks = try await repository.timeBlocks(for: task.id).filter {
                $0.interval.start < day.end && $0.interval.end > day.start
            }
            let hasDatePreference = task.dueDate == date || task.preferredTime?.date == date
            guard hasDatePreference || !dayTimeBlocks.isEmpty else { continue }

            if task.isCompleted {
                completedTasks.append(task)
            } else if !dayTimeBlocks.isEmpty {
                scheduledTasks.append(.init(task: task, timeBlocks: dayTimeBlocks))
            } else {
                unscheduledTasks.append(task)
            }
        }

        return DailyPlan(
            date: date,
            scheduledTasks: scheduledTasks,
            unscheduledTasks: unscheduledTasks,
            completedTasks: completedTasks
        )
    }
}
