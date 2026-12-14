import Foundation
import Testing
@testable import Flow

@MainActor
@Test func todayViewModelLoadsPersistedTasksAndRefreshesCompletion() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let dependencies = FlowDependencies(modelContainer: container)
    let calendar = LocalPlanningDate.calendar()
    let date = try #require(LocalPlanningDate.today(in: calendar))
    let task = try await dependencies.taskOperations.createTask(title: "Finish review", dueDate: date)
    let model = TodayViewModel(dependencies: dependencies)

    await model.load()
    #expect(model.dailyPlan?.unscheduledTasks.map(\.id) == [task.id])

    await model.toggleCompletion(for: task)

    #expect(model.dailyPlan?.completedTasks.map(\.id) == [task.id])
    #expect(model.errorMessage == nil)
}

@Test func todayTimeSummaryUsesWholeGregorianDayAndFreeIntervals() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let date = try CalendarDate(year: 2026, month: 12, day: 12)
    let day = try #require(PlanningDateMath.dayInterval(for: date, calendar: calendar))

    let emptyDay = try #require(TodayTimeSummary.make(
        for: dailyPlan(date: date, freeIntervals: [day]),
        calendar: calendar
    ))
    #expect(emptyDay.planned == 0)
    #expect(emptyDay.leftOpen == 24 * 60 * 60)
    #expect(emptyDay.plannedFraction == 0)

    let morningFree = try ScheduledInterval(
        start: day.start,
        end: day.start.addingTimeInterval(9 * 60 * 60)
    )
    let afternoonFree = try ScheduledInterval(
        start: day.start.addingTimeInterval(13 * 60 * 60),
        end: day.end
    )
    let partialDay = try #require(TodayTimeSummary.make(
        for: dailyPlan(date: date, freeIntervals: [morningFree, afternoonFree]),
        calendar: calendar
    ))
    #expect(partialDay.planned == 4 * 60 * 60)
    #expect(partialDay.leftOpen == 20 * 60 * 60)
    #expect(partialDay.plannedFraction == 1.0 / 6.0)

    let fullyOccupiedDay = try #require(TodayTimeSummary.make(
        for: dailyPlan(date: date, freeIntervals: []),
        calendar: calendar
    ))
    #expect(fullyOccupiedDay.planned == 24 * 60 * 60)
    #expect(fullyOccupiedDay.leftOpen == 0)
    #expect(fullyOccupiedDay.plannedFraction == 1)
}

@MainActor
@Test func todayTaskCreationPersistsAndAppearsAsUnscheduledOnReturn() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let dependencies = FlowDependencies(modelContainer: container)
    let model = TodayViewModel(dependencies: dependencies)
    await model.load()
    let planningDate = try #require(model.dailyPlan?.date)

    let created = await model.createTask(
        title: "Call the dentist",
        projectID: nil,
        dueDate: nil,
        estimatedDuration: .seconds(1_800)
    )

    #expect(created)
    #expect(model.dailyPlan?.date == planningDate)
    #expect(model.dailyPlan?.unscheduledTasks.map(\.title) == ["Call the dentist"])
    #expect(model.dailyPlan?.freeIntervals.count == 1)
    #expect(try await dependencies.timeBlockOperations.timeBlocks(for: try #require(
        model.dailyPlan?.unscheduledTasks.first?.id
    )).isEmpty)

    let returnedModel = TodayViewModel(dependencies: dependencies)
    await returnedModel.load()
    #expect(returnedModel.dailyPlan?.unscheduledTasks.map(\.title) == ["Call the dentist"])
}

@Test func todayTimeSummaryUsesCalendarLengthAcrossDaylightSavingTime() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Madrid"))
    let date = try CalendarDate(year: 2026, month: 3, day: 29)
    let day = try #require(PlanningDateMath.dayInterval(for: date, calendar: calendar))
    let summary = try #require(TodayTimeSummary.make(
        for: dailyPlan(date: date, freeIntervals: [day]),
        calendar: calendar
    ))

    #expect(summary.day == 23 * 60 * 60)
    #expect(summary.leftOpen == 23 * 60 * 60)
    #expect(summary.planned == 0)
}

@MainActor
@Test func todayTimeSummaryCountsOverlappingAndCompletedBlocksOnce() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let dependencies = FlowDependencies(modelContainer: container)
    let calendar = LocalPlanningDate.calendar()
    let date = try #require(LocalPlanningDate.today(in: calendar))
    let day = try #require(PlanningDateMath.dayInterval(for: date, calendar: calendar))
    let activeTask = try await dependencies.taskOperations.createTask(title: "Active", dueDate: date)
    let completedTask = try await dependencies.taskOperations.createTask(title: "Completed", dueDate: date)
    _ = try await dependencies.timeBlockOperations.createTimeBlock(
        taskID: activeTask.id,
        interval: ScheduledInterval(
            start: day.start.addingTimeInterval(9 * 60 * 60),
            end: day.start.addingTimeInterval(11 * 60 * 60)
        )
    )
    _ = try await dependencies.timeBlockOperations.createTimeBlock(
        taskID: completedTask.id,
        interval: ScheduledInterval(
            start: day.start.addingTimeInterval(10 * 60 * 60),
            end: day.start.addingTimeInterval(13 * 60 * 60)
        )
    )
    try await dependencies.taskOperations.setCompletion(of: completedTask.id, to: true)

    let plan = try await dependencies.dailyPlanOperations.dailyPlan(for: date, calendar: calendar)
    let summary = try #require(TodayTimeSummary.make(for: plan, calendar: calendar))

    #expect(plan.completedScheduledTasks.map(\.task.id) == [completedTask.id])
    #expect(summary.planned == 4 * 60 * 60)
    #expect(summary.leftOpen == summary.day - 4 * 60 * 60)
}

@MainActor
@Test func planViewModelRejectsWithoutWritingAndRefreshesAfterAcceptance() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let dependencies = FlowDependencies(modelContainer: container)
    let date = try CalendarDate(year: 2026, month: 11, day: 29)
    let task = try await dependencies.taskOperations.createTask(
        title: "Prepare report",
        dueDate: date,
        estimatedDuration: .seconds(1_800)
    )
    let model = PlanViewModel(dependencies: dependencies, initialDate: date)

    await model.load()
    await model.generateProposal()
    #expect(model.proposalReview?.proposal.newTimeBlocks.count == 1)
    #expect(try await dependencies.timeBlockOperations.timeBlocks(for: task.id).isEmpty)

    model.rejectProposal()
    #expect(model.proposalReview == nil)
    #expect(try await dependencies.timeBlockOperations.timeBlocks(for: task.id).isEmpty)

    await model.generateProposal()
    await model.acceptProposal()

    #expect(model.proposalReview == nil)
    #expect(model.dailyPlan?.scheduledTasks.map(\.task.id) == [task.id])
    #expect(try await dependencies.timeBlockOperations.timeBlocks(for: task.id).count == 1)
    #expect(model.errorMessage == nil)
}

private func dailyPlan(date: CalendarDate, freeIntervals: [ScheduledInterval]) -> DailyPlan {
    DailyPlan(
        date: date,
        scheduledTasks: [],
        completedScheduledTasks: [],
        unscheduledTasks: [],
        completedTasks: [],
        freeIntervals: freeIntervals
    )
}
