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
    #expect(plan.scheduledTasks.first?.timeBlocks.first?.interval == interval)
    #expect(plan.unscheduledTasks.map(\.id) == [unscheduled.id])
    #expect(plan.completedTasks.map(\.id) == [completed.id])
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
