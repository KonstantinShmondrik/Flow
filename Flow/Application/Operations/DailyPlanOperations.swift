import Foundation

struct DailyPlan: Equatable, Sendable {
    let date: CalendarDate
    let scheduledTasks: [ScheduledTask]
    let completedScheduledTasks: [ScheduledTask]
    let unscheduledTasks: [Task]
    let completedTasks: [Task]
    let freeIntervals: [ScheduledInterval]

    struct ScheduledTask: Equatable, Sendable {
        let task: Task
        let timeBlocks: [VisibleTimeBlock]
    }

    struct VisibleTimeBlock: Equatable, Sendable {
        let timeBlock: TimeBlock
        let visibleInterval: ScheduledInterval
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
        guard let day = PlanningDateMath.dayInterval(for: date, calendar: calendar) else {
            throw DailyPlanError.dateCannotBeResolved
        }

        var scheduledTasks: [DailyPlan.ScheduledTask] = []
        var completedScheduledTasks: [DailyPlan.ScheduledTask] = []
        var unscheduledTasks: [Task] = []
        var completedTasks: [Task] = []
        let data = try await repository.planningData()
        let blocksByTask = Dictionary(grouping: data.timeBlocks, by: \.taskID)

        for task in data.tasks.sorted(by: { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }) {
            let dayTimeBlocks = (blocksByTask[task.id] ?? []).compactMap { block -> DailyPlan.VisibleTimeBlock? in
                guard let visibleInterval = PlanningDateMath.intersection(block.interval, day) else {
                    return nil
                }
                return DailyPlan.VisibleTimeBlock(timeBlock: block, visibleInterval: visibleInterval)
            }
            let hasDatePreference = task.dueDate == date || task.preferredTime?.date == date
            let isPlannedForDate = task.planningDate == date
            let shouldCarryForward = !task.isCompleted && task.planningDate.map { $0 < date } == true
            guard hasDatePreference || isPlannedForDate || shouldCarryForward || !dayTimeBlocks.isEmpty else {
                continue
            }

            if task.isCompleted {
                if dayTimeBlocks.isEmpty {
                    completedTasks.append(task)
                } else {
                    completedScheduledTasks.append(.init(task: task, timeBlocks: dayTimeBlocks))
                }
            } else if !dayTimeBlocks.isEmpty {
                scheduledTasks.append(.init(task: task, timeBlocks: dayTimeBlocks))
            } else {
                unscheduledTasks.append(task)
            }
        }

        let freeIntervals = freeIntervals(in: day, occupiedBy: data.timeBlocks)

        return DailyPlan(
            date: date,
            scheduledTasks: scheduledTasks,
            completedScheduledTasks: completedScheduledTasks,
            unscheduledTasks: unscheduledTasks,
            completedTasks: completedTasks,
            freeIntervals: freeIntervals
        )
    }

    private func freeIntervals(in day: ScheduledInterval, occupiedBy timeBlocks: [TimeBlock]) -> [ScheduledInterval] {
        let occupied = timeBlocks.compactMap { PlanningDateMath.intersection($0.interval, day) }
            .sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        var mergedOccupied: [ScheduledInterval] = []

        for interval in occupied {
            guard let last = mergedOccupied.popLast() else {
                mergedOccupied.append(interval)
                continue
            }
            if interval.start <= last.end,
               let merged = try? ScheduledInterval(start: last.start, end: max(last.end, interval.end)) {
                mergedOccupied.append(merged)
            } else {
                mergedOccupied.append(last)
                mergedOccupied.append(interval)
            }
        }

        var free: [ScheduledInterval] = []
        var cursor = day.start
        for interval in mergedOccupied {
            if cursor < interval.start,
               let gap = try? ScheduledInterval(start: cursor, end: interval.start) {
                free.append(gap)
            }
            cursor = max(cursor, interval.end)
        }
        if cursor < day.end, let gap = try? ScheduledInterval(start: cursor, end: day.end) {
            free.append(gap)
        }
        return free
    }
}
