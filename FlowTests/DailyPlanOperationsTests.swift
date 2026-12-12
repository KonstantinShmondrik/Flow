import Foundation
import Testing
@testable import Flow

@Test func dailyPlanGroupsDateRelevantScheduledUnscheduledAndCompletedTasks() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let timeBlockOperations = TimeBlockOperations(repository: repository)
    let planOperations = DailyPlanOperations(repository: repository)
    let date = try CalendarDate(year: 2026, month: 11, day: 29)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))

    let scheduled = try await taskOperations.createTask(title: "Scheduled")
    let unscheduled = try await taskOperations.createTask(title: "Due today", dueDate: date)
    let completed = try await taskOperations.createTask(
        title: "Preferred today",
        preferredTime: PreferredTime(date: date, period: .morning)
    )
    _ = try await taskOperations.createTask(
        title: "Another day",
        dueDate: try CalendarDate(year: 2026, month: 11, day: 30)
    )
    try await taskOperations.setCompletion(of: completed.id, to: true)

    let start = try #require(calendar.date(from: DateComponents(
        year: date.year,
        month: date.month,
        day: date.day,
        hour: 9
    )))
    let end = try #require(calendar.date(byAdding: .hour, value: 1, to: start))
    let interval = try ScheduledInterval(start: start, end: end)
    _ = try await timeBlockOperations.createTimeBlock(taskID: scheduled.id, interval: interval)

    let plan = try await planOperations.dailyPlan(for: date, calendar: calendar)

    #expect(plan.date == date)
    #expect(plan.scheduledTasks.map(\.task.id) == [scheduled.id])
    #expect(plan.scheduledTasks.first?.timeBlocks.first?.timeBlock.interval == interval)
    #expect(plan.scheduledTasks.first?.timeBlocks.first?.visibleInterval == interval)
    #expect(plan.unscheduledTasks.map(\.id) == [unscheduled.id])
    #expect(plan.completedTasks.map(\.id) == [completed.id])
    #expect(plan.freeIntervals.count == 2)
}

@Test func dailyPlanClipsCrossMidnightBlocksAndSubtractsAllOccupiedIntervals() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let timeBlockOperations = TimeBlockOperations(repository: repository)
    let operations = DailyPlanOperations(repository: repository)
    let date = try CalendarDate(year: 2026, month: 11, day: 29)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let day = try #require(PlanningDateMath.dayInterval(for: date, calendar: calendar))
    let completed = try await taskOperations.createTask(title: "Completed commitment")
    let first = try await taskOperations.createTask(title: "First block")
    let second = try await taskOperations.createTask(title: "Overlapping block")
    try await taskOperations.setCompletion(of: completed.id, to: true)

    let previousDayStart = try #require(calendar.date(byAdding: .day, value: -1, to: day.start))
    let previousDayLate = try #require(calendar.date(byAdding: .hour, value: 23, to: previousDayStart))
    let midnightEnd = try #require(calendar.date(byAdding: .hour, value: 2, to: day.start))
    let midnightOccupancy = try ScheduledInterval(start: previousDayLate, end: midnightEnd)
    let morningBlock = try ScheduledInterval(
        start: try #require(calendar.date(byAdding: .hour, value: 9, to: day.start)),
        end: try #require(calendar.date(byAdding: .hour, value: 10, to: day.start))
    )
    let overlappingBlock = try ScheduledInterval(
        start: try #require(calendar.date(byAdding: .minute, value: 30, to: morningBlock.start)),
        end: try #require(calendar.date(byAdding: .hour, value: 11, to: day.start))
    )
    _ = try await timeBlockOperations.createTimeBlock(taskID: completed.id, interval: midnightOccupancy)
    _ = try await timeBlockOperations.createTimeBlock(taskID: first.id, interval: morningBlock)
    _ = try await timeBlockOperations.createTimeBlock(taskID: second.id, interval: overlappingBlock)

    let plan = try await operations.dailyPlan(for: date, calendar: calendar)

    #expect(plan.completedScheduledTasks.count == 1)
    #expect(plan.completedScheduledTasks[0].timeBlocks[0].visibleInterval.start == day.start)
    #expect(plan.completedScheduledTasks[0].timeBlocks[0].visibleInterval.end == midnightOccupancy.end)
    #expect(plan.completedScheduledTasks[0].timeBlocks[0].timeBlock.interval == midnightOccupancy)
    #expect(plan.freeIntervals.count == 2)
    #expect(plan.freeIntervals[0].start == midnightEnd)
    #expect(plan.freeIntervals[0].end == morningBlock.start)
    #expect(plan.freeIntervals[1].start == overlappingBlock.end)
    #expect(plan.freeIntervals[1].end == day.end)
}

@Test func dailyPlanRequiresGregorianCalendar() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let operations = DailyPlanOperations(repository: repository)
    let date = try CalendarDate(year: 2026, month: 11, day: 29)

    do {
        _ = try await operations.dailyPlan(for: date, calendar: Calendar(identifier: .hebrew))
        Issue.record("Expected DailyPlan to require a Gregorian Calendar")
    } catch let error as DailyPlanError {
        #expect(error == .calendarMustBeGregorian)
    }
}

@Test func emptyDailyPlanReportsTheWholeDayAsFree() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let operations = DailyPlanOperations(
        repository: SwiftDataLocalRepositories(modelContainer: container)
    )
    let date = try CalendarDate(year: 2026, month: 11, day: 29)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let day = try #require(PlanningDateMath.dayInterval(for: date, calendar: calendar))

    let plan = try await operations.dailyPlan(for: date, calendar: calendar)

    #expect(plan.freeIntervals == [day])
    #expect(plan.scheduledTasks.isEmpty)
    #expect(plan.unscheduledTasks.isEmpty)
    #expect(plan.completedTasks.isEmpty)
}
