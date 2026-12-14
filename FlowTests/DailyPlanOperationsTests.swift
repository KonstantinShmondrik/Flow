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

@Test func planningDateIncludesTasksOnAssignedDayAndCarriesUnfinishedTasksForward() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let planOperations = DailyPlanOperations(repository: repository)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))

    let yesterday = try CalendarDate(year: 2026, month: 12, day: 11)
    let today = try CalendarDate(year: 2026, month: 12, day: 12)
    let tomorrow = try CalendarDate(year: 2026, month: 12, day: 13)
    let assignedToday = try await taskOperations.createTask(title: "Today", planningDate: today)
    let carriedForward = try await taskOperations.createTask(title: "Carry forward", planningDate: yesterday)
    let future = try await taskOperations.createTask(title: "Future", planningDate: tomorrow)
    let completedYesterday = try await taskOperations.createTask(
        title: "Completed yesterday",
        planningDate: yesterday
    )
    let completedToday = try await taskOperations.createTask(title: "Completed today", planningDate: today)
    try await taskOperations.setCompletion(of: completedYesterday.id, to: true)
    try await taskOperations.setCompletion(of: completedToday.id, to: true)

    let yesterdayPlan = try await planOperations.dailyPlan(for: yesterday, calendar: calendar)
    #expect(yesterdayPlan.unscheduledTasks.map(\.id) == [carriedForward.id])
    #expect(yesterdayPlan.completedTasks.map(\.id) == [completedYesterday.id])

    let todayPlan = try await planOperations.dailyPlan(for: today, calendar: calendar)
    #expect(Set(todayPlan.unscheduledTasks.map(\.id)) == Set([assignedToday.id, carriedForward.id]))
    #expect(todayPlan.completedTasks.map(\.id) == [completedToday.id])
    #expect(!todayPlan.unscheduledTasks.contains(where: { $0.id == future.id }))

    let restoredCarryForward = try #require(try await taskOperations.task(for: carriedForward.id))
    #expect(restoredCarryForward.planningDate == yesterday)
    #expect(restoredCarryForward.dueDate == nil)
    #expect(restoredCarryForward.preferredTime == nil)
    #expect(try await taskOperations.tasks().count == 5)
    #expect(try await TimeBlockOperations(repository: repository).timeBlocks(for: carriedForward.id).isEmpty)
}

@Test func carriedForwardTaskPreservesDatesAndExistingTimeBlock() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let timeBlockOperations = TimeBlockOperations(repository: repository)
    let planOperations = DailyPlanOperations(repository: repository)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))

    let yesterday = try CalendarDate(year: 2026, month: 12, day: 11)
    let today = try CalendarDate(year: 2026, month: 12, day: 12)
    let dueDate = try CalendarDate(year: 2026, month: 12, day: 20)
    let preferredDate = try CalendarDate(year: 2026, month: 12, day: 18)
    let originalTask = try await taskOperations.createTask(
        title: "Carry forward with details",
        planningDate: yesterday,
        dueDate: dueDate,
        preferredTime: PreferredTime(date: preferredDate, period: .afternoon),
        priority: .high,
        estimatedDuration: .seconds(1_800),
        notes: "Keep the original details",
        schedulingPolicy: .fixed
    )
    let blockStart = try #require(calendar.date(from: DateComponents(
        year: yesterday.year,
        month: yesterday.month,
        day: yesterday.day,
        hour: 10
    )))
    let blockEnd = try #require(calendar.date(byAdding: .hour, value: 1, to: blockStart))
    let originalInterval = try ScheduledInterval(start: blockStart, end: blockEnd)
    let originalBlock = try await timeBlockOperations.createTimeBlock(
        taskID: originalTask.id,
        interval: originalInterval
    )

    let plan = try await planOperations.dailyPlan(for: today, calendar: calendar)

    #expect(plan.unscheduledTasks == [originalTask])
    #expect(plan.scheduledTasks.isEmpty)

    let restoredTask = try #require(try await taskOperations.task(for: originalTask.id))
    #expect(restoredTask.id == originalTask.id)
    #expect(restoredTask.title == originalTask.title)
    #expect(restoredTask.projectID == originalTask.projectID)
    #expect(restoredTask.planningDate == yesterday)
    #expect(restoredTask.dueDate == dueDate)
    #expect(restoredTask.preferredTime == originalTask.preferredTime)
    #expect(restoredTask.priority == originalTask.priority)
    #expect(restoredTask.estimatedDuration == originalTask.estimatedDuration)
    #expect(restoredTask.notes == originalTask.notes)
    #expect(restoredTask.isCompleted == originalTask.isCompleted)
    #expect(restoredTask.schedulingPolicy == originalTask.schedulingPolicy)
    let restoredBlocks = try await timeBlockOperations.timeBlocks(for: originalTask.id)
    #expect(restoredBlocks.count == 1)
    let restoredBlock = try #require(restoredBlocks.first)
    #expect(restoredBlock.id == originalBlock.id)
    #expect(restoredBlock.taskID == originalBlock.taskID)
    #expect(restoredBlock.interval == originalInterval)
}

@Test func explicitlyUpdatingPlanningDateMovesTaskToNewDay() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let firstDate = try CalendarDate(year: 2026, month: 12, day: 12)
    let nextDate = try CalendarDate(year: 2026, month: 12, day: 13)
    var task = try await taskOperations.createTask(title: "Move me", planningDate: firstDate)

    task.planningDate = nextDate
    try await taskOperations.updateTask(task)

    #expect(try await taskOperations.task(for: task.id)?.planningDate == nextDate)
}
