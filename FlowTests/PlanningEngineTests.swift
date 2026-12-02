// swiftlint:disable file_length
import Foundation
import Testing
@testable import Flow

@Test func planningEngineSchedulesAcrossMidnightAsOneContinuousBlock() throws {
    let start = try utcDate(year: 2026, month: 11, day: 16, hour: 22)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 2)
    let task = Task(title: "Overnight work", estimatedDuration: .seconds(14_400))
    let available = try interval(start, end)
    let proposal = try PlanningEngine().plan(input(period: available, available: [available], tasks: [task]))

    #expect(proposal.newTimeBlocks == [ProposedTimeBlock(taskID: task.id, interval: available)])
    #expect(proposal.remainingConflicts.isEmpty)
    #expect(proposal.unscheduledTasks.isEmpty)
}

@Test func planningEnginePreservesBoundaryCrossingBlockAndReservesIntersection() throws {
    let periodStart = try utcDate(year: 2026, month: 11, day: 17, hour: 0)
    let periodEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 4)
    let blockStart = try utcDate(year: 2026, month: 11, day: 16, hour: 22)
    let blockEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 1)
    let period = try interval(periodStart, periodEnd)
    let crossingBlock = TimeBlock(
        taskID: TaskID(rawValue: uuid(1)),
        interval: try interval(blockStart, blockEnd)
    )
    let existingTask = Task(id: crossingBlock.taskID, title: "Overnight", schedulingPolicy: .flexible)
    let newTask = Task(title: "New task", estimatedDuration: .seconds(7_200))
    let proposal = try PlanningEngine().plan(input(
        period: period,
        available: [period],
        tasks: [existingTask, newTask],
        blocks: [crossingBlock]
    ))

    #expect(proposal.retainedTimeBlocks.contains(crossingBlock))
    #expect(proposal.movedTimeBlocks.isEmpty)
    #expect(proposal.newTimeBlocks.first?.taskID == newTask.id)
    #expect(proposal.unscheduledTasks.isEmpty)
    let expectedStart = try utcDate(year: 2026, month: 11, day: 17, hour: 1)
    let expectedEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 3)
    #expect(proposal.newTimeBlocks.first?.interval.start == expectedStart)
    #expect(proposal.newTimeBlocks.first?.interval.end == expectedEnd)
}

@Test func planningEngineReportsConflictWithBlockStartedBeforePeriod() throws {
    let periodStart = try utcDate(year: 2026, month: 11, day: 17, hour: 0)
    let periodEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 3)
    let firstTask = Task(title: "First", schedulingPolicy: .fixed)
    let secondTask = Task(title: "Second", schedulingPolicy: .fixed)
    let firstBlock = TimeBlock(
        taskID: firstTask.id,
        interval: try interval(
            utcDate(year: 2026, month: 11, day: 16, hour: 22),
            utcDate(year: 2026, month: 11, day: 17, hour: 1)
        )
    )
    let secondBlock = TimeBlock(
        taskID: secondTask.id,
        interval: try interval(
            utcDate(year: 2026, month: 11, day: 17, hour: 0, minute: 30),
            utcDate(year: 2026, month: 11, day: 17, hour: 1, minute: 30)
        )
    )
    let proposal = try PlanningEngine().plan(input(
        period: interval(periodStart, periodEnd),
        available: [interval(periodStart, periodEnd)],
        tasks: [firstTask, secondTask],
        blocks: [firstBlock, secondBlock]
    ))

    #expect(proposal.originalConflicts.count == 1)
    #expect(proposal.remainingConflicts == proposal.originalConflicts)
    let expectedOverlap = try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 0, minute: 30),
        utcDate(year: 2026, month: 11, day: 17, hour: 1)
    )
    #expect(proposal.originalConflicts.first?.overlap == expectedOverlap)
}

@Test func planningEnginePreservesBlocksOutsidePlanningPeriodInProposal() throws {
    let periodStart = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let periodEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 10)
    let task = Task(title: "Previously scheduled", schedulingPolicy: .flexible)
    let outsideBlock = TimeBlock(taskID: task.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 7),
        utcDate(year: 2026, month: 11, day: 17, hour: 8)
    ))

    let proposal = try PlanningEngine().plan(input(
        period: interval(periodStart, periodEnd),
        available: [interval(periodStart, periodEnd)],
        tasks: [task],
        blocks: [outsideBlock]
    ))

    #expect(proposal.preservedTimeBlocksOutsidePlanningPeriod == [outsideBlock])
    #expect(proposal.retainedTimeBlocks.isEmpty)
    #expect(proposal.movedTimeBlocks.isEmpty)
    #expect(proposal.replacedTimeBlocks.isEmpty)
    #expect(proposal.newTimeBlocks.isEmpty)
    #expect(proposal.unscheduledTasks == [.init(taskID: task.id, reason: .missingEstimatedDuration)])
}

@Test func planningEnginePreservesBlocksWhenBoundaryPreventsConsolidation() throws {
    let periodStart = try utcDate(year: 2026, month: 11, day: 17, hour: 0)
    let periodEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 4)
    let task = Task(
        title: "Cannot consolidate boundary block",
        estimatedDuration: .seconds(3_600),
        schedulingPolicy: .flexible
    )
    let crossingBlock = TimeBlock(taskID: task.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 16, hour: 23),
        utcDate(year: 2026, month: 11, day: 17, hour: 1)
    ))
    let inPeriodBlock = TimeBlock(taskID: task.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 2),
        utcDate(year: 2026, month: 11, day: 17, hour: 2, minute: 30)
    ))

    let proposal = try PlanningEngine().plan(input(
        period: interval(periodStart, periodEnd),
        available: [interval(periodStart, periodEnd)],
        tasks: [task],
        blocks: [crossingBlock, inPeriodBlock]
    ))

    #expect(proposal.retainedTimeBlocks.count == 2)
    #expect(proposal.retainedTimeBlocks.contains(crossingBlock))
    #expect(proposal.retainedTimeBlocks.contains(inPeriodBlock))
    #expect(proposal.retainedTimeBlocks.first(where: { $0.id == crossingBlock.id })?.interval == crossingBlock.interval)
    #expect(proposal.retainedTimeBlocks.first(where: { $0.id == inPeriodBlock.id })?.interval == inPeriodBlock.interval)
    #expect(proposal.movedTimeBlocks.isEmpty)
    #expect(proposal.replacedTimeBlocks.isEmpty)
    #expect(proposal.newTimeBlocks.isEmpty)
    #expect(proposal.unscheduledTasks == [UnscheduledTask(
        taskID: task.id,
        reason: .existingBlockCrossesPlanningPeriod
    )])
}

@Test func planningEngineUsesCompletionCalendarDayForDueDate() throws {
    let mondayStart = try utcDate(year: 2026, month: 11, day: 16, hour: 22)
    let tuesdayEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 2)
    let period = try interval(mondayStart, tuesdayEnd)
    let available = [period]
    let mondayTask = Task(
        title: "Due Monday",
        dueDate: try CalendarDate(year: 2026, month: 11, day: 16),
        estimatedDuration: .seconds(14_400)
    )
    let tuesdayTask = Task(
        title: "Due Tuesday",
        dueDate: try CalendarDate(year: 2026, month: 11, day: 17),
        estimatedDuration: .seconds(14_400)
    )

    let mondayProposal = try PlanningEngine().plan(input(period: period, available: available, tasks: [mondayTask]))
    let tuesdayProposal = try PlanningEngine().plan(input(period: period, available: available, tasks: [tuesdayTask]))

    #expect(mondayProposal.newTimeBlocks.isEmpty)
    #expect(mondayProposal.unscheduledTasks == [.init(taskID: mondayTask.id, reason: .deadlineCannotBeMet)])
    #expect(tuesdayProposal.newTimeBlocks.first?.interval.end == tuesdayEnd)
    #expect(tuesdayProposal.unscheduledTasks.isEmpty)
}

@Test func planningEnginePrefersStartDateAcrossMidnight() throws {
    let mondayStart = try utcDate(year: 2026, month: 11, day: 16, hour: 22)
    let tuesdayEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 2)
    let task = Task(
        title: "Preferred Monday start",
        preferredTime: PreferredTime(
            date: try CalendarDate(year: 2026, month: 11, day: 16),
            period: .anytime
        ),
        estimatedDuration: .seconds(14_400)
    )
    let window = try interval(mondayStart, tuesdayEnd)
    let proposal = try PlanningEngine().plan(input(period: window, available: [window], tasks: [task]))

    #expect(proposal.newTimeBlocks.first?.interval.start == mondayStart)
    #expect(proposal.newTimeBlocks.first?.interval.end == tuesdayEnd)
}

@Test func planningEngineOrdersTasksByPriorityDueDateAndStableID() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 13)
    let period = try interval(start, end)
    let highLaterDue = Task(
        id: TaskID(rawValue: uuid(1)), title: "High later",
        dueDate: try CalendarDate(year: 2026, month: 11, day: 19), priority: .high,
        estimatedDuration: .seconds(3_600)
    )
    let highEarlierDue = Task(
        id: TaskID(rawValue: uuid(2)), title: "High earlier",
        dueDate: try CalendarDate(year: 2026, month: 11, day: 18), priority: .high,
        estimatedDuration: .seconds(3_600)
    )
    let normalTask = Task(
        id: TaskID(rawValue: uuid(3)), title: "Normal", priority: .normal, estimatedDuration: .seconds(3_600)
    )
    let lowTask = Task(
        id: TaskID(rawValue: uuid(4)), title: "Low", priority: .low, estimatedDuration: .seconds(3_600)
    )
    let nilPriorityTask = Task(
        id: TaskID(rawValue: uuid(5)), title: "No priority", estimatedDuration: .seconds(3_600)
    )
    let proposal = try PlanningEngine().plan(input(
        period: period,
        available: [period],
        tasks: [nilPriorityTask, lowTask, normalTask, highLaterDue, highEarlierDue]
    ))
    let reversedProposal = try PlanningEngine().plan(input(
        period: period,
        available: [period],
        tasks: [highEarlierDue, highLaterDue, normalTask, lowTask, nilPriorityTask]
    ))
    let starts = Dictionary(uniqueKeysWithValues: proposal.newTimeBlocks.map { ($0.taskID, $0.interval.start) })

    #expect(reversedProposal == proposal)
    #expect(starts[highEarlierDue.id] == start)
    #expect(starts[highLaterDue.id] == start.addingTimeInterval(3_600))
    #expect(starts[normalTask.id] == start.addingTimeInterval(7_200))
    #expect(starts[lowTask.id] == start.addingTimeInterval(10_800))
    #expect(starts[nilPriorityTask.id] == nil)
    #expect(proposal.unscheduledTasks.last?.reason == .insufficientAvailableTime)
}

@Test func planningEngineOrdersDueTasksBeforeUndatedTasksAndBreaksTiesByID() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 12)
    let period = try interval(start, end)
    let undated = Task(
        id: TaskID(rawValue: uuid(1)), title: "Undated", priority: .normal,
        estimatedDuration: .seconds(3_600)
    )
    let dueHigherID = Task(
        id: TaskID(rawValue: uuid(4)), title: "Due, higher ID",
        dueDate: try CalendarDate(year: 2026, month: 11, day: 18), priority: .normal,
        estimatedDuration: .seconds(3_600)
    )
    let dueLowerID = Task(
        id: TaskID(rawValue: uuid(2)), title: "Due, lower ID",
        dueDate: try CalendarDate(year: 2026, month: 11, day: 18), priority: .normal,
        estimatedDuration: .seconds(3_600)
    )

    let proposal = try PlanningEngine().plan(input(
        period: period,
        available: [period],
        tasks: [undated, dueHigherID, dueLowerID]
    ))
    let starts = Dictionary(uniqueKeysWithValues: proposal.newTimeBlocks.map { ($0.taskID, $0.interval.start) })

    #expect(starts[dueLowerID.id] == start)
    #expect(starts[dueHigherID.id] == start.addingTimeInterval(3_600))
    #expect(starts[undated.id] == start.addingTimeInterval(7_200))
}

@Test func planningEnginePreservesSuitableExistingBlockWithoutEstimate() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 11)
    let task = Task(title: "Already scheduled", schedulingPolicy: .flexible)
    let block = TimeBlock(taskID: task.id, interval: try interval(start, end))
    let proposal = try PlanningEngine().plan(input(
        period: interval(start, end),
        available: [interval(start, end)],
        tasks: [task],
        blocks: [block]
    ))

    #expect(proposal.retainedTimeBlocks == [block])
    #expect(proposal.unscheduledTasks.isEmpty)
}

@Test func planningEngineMovesLowerPriorityOverlappingFlexibleBlock() throws {
    let dayStart = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let dayEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 12)
    let high = Task(id: TaskID(rawValue: uuid(1)), title: "High", priority: .high, schedulingPolicy: .flexible)
    let low = Task(
        id: TaskID(rawValue: uuid(2)), title: "Low", priority: .low,
        estimatedDuration: .seconds(3_600), schedulingPolicy: .flexible
    )
    let highBlock = TimeBlock(taskID: high.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 9),
        utcDate(year: 2026, month: 11, day: 17, hour: 10)
    ))
    let lowBlock = TimeBlock(taskID: low.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 9, minute: 30),
        utcDate(year: 2026, month: 11, day: 17, hour: 10, minute: 30)
    ))
    let proposal = try PlanningEngine().plan(input(
        period: interval(dayStart, dayEnd),
        available: [interval(dayStart, dayEnd)],
        tasks: [low, high],
        blocks: [lowBlock, highBlock]
    ))
    let reversedProposal = try PlanningEngine().plan(input(
        period: interval(dayStart, dayEnd),
        available: [interval(dayStart, dayEnd)],
        tasks: [high, low],
        blocks: [highBlock, lowBlock]
    ))

    let expectedMove = MovedTimeBlock(
        id: lowBlock.id,
        taskID: low.id,
        originalInterval: lowBlock.interval,
        proposedInterval: try interval(
            utcDate(year: 2026, month: 11, day: 17, hour: 10),
            utcDate(year: 2026, month: 11, day: 17, hour: 11)
        )
    )
    #expect(proposal.movedTimeBlocks == [expectedMove])
    #expect(reversedProposal == proposal)
    #expect(proposal.originalConflicts.count == 1)
    #expect(proposal.remainingConflicts.isEmpty)
}

@Test func planningEnginePreservesUnmovableOverlappingFlexibleBlock() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let availableEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 10)
    let periodEnd = try utcDate(year: 2026, month: 11, day: 17, hour: 11)
    let first = Task(id: TaskID(rawValue: uuid(1)), title: "First", priority: .high, schedulingPolicy: .flexible)
    let second = Task(
        id: TaskID(rawValue: uuid(2)), title: "Second", priority: .low,
        estimatedDuration: .seconds(7_200), schedulingPolicy: .flexible
    )
    let firstBlock = TimeBlock(taskID: first.id, interval: try interval(start, availableEnd))
    let secondBlock = TimeBlock(taskID: second.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 9, minute: 30),
        utcDate(year: 2026, month: 11, day: 17, hour: 10, minute: 30)
    ))
    let proposal = try PlanningEngine().plan(input(
        period: interval(start, periodEnd),
        available: [interval(start, availableEnd)],
        tasks: [second, first],
        blocks: [firstBlock, secondBlock]
    ))

    #expect(proposal.retainedTimeBlocks.contains(firstBlock))
    #expect(proposal.retainedTimeBlocks.contains(secondBlock))
    #expect(proposal.originalConflicts.count == 1)
    #expect(proposal.remainingConflicts == proposal.originalConflicts)
    #expect(proposal.unscheduledTasks == [UnscheduledTask(
        taskID: second.id,
        reason: .insufficientAvailableTime
    )])
}

@Test func planningEngineKeepsMissingDurationReasonForConflictingBlock() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 11)
    let high = Task(id: TaskID(rawValue: uuid(1)), title: "High", priority: .high)
    let low = Task(id: TaskID(rawValue: uuid(2)), title: "No estimate", priority: .low)
    let highBlock = TimeBlock(taskID: high.id, interval: try interval(
        start,
        utcDate(year: 2026, month: 11, day: 17, hour: 10)
    ))
    let lowBlock = TimeBlock(taskID: low.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 9, minute: 30),
        utcDate(year: 2026, month: 11, day: 17, hour: 10, minute: 30)
    ))
    let period = try interval(start, end)
    let proposal = try PlanningEngine().plan(input(
        period: period,
        available: [period],
        tasks: [high, low],
        blocks: [highBlock, lowBlock]
    ))

    #expect(proposal.unscheduledTasks == [UnscheduledTask(
        taskID: low.id,
        reason: .missingEstimatedDuration
    )])
    #expect(proposal.remainingConflicts.count == 1)
}

@Test func planningEngineKeepsDeadlineReasonForConflictingBlock() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 11)
    let high = Task(id: TaskID(rawValue: uuid(1)), title: "High", priority: .high)
    let low = Task(
        id: TaskID(rawValue: uuid(2)), title: "Past deadline",
        dueDate: try CalendarDate(year: 2026, month: 11, day: 16),
        priority: .low,
        estimatedDuration: .seconds(3_600)
    )
    let highBlock = TimeBlock(taskID: high.id, interval: try interval(
        start,
        utcDate(year: 2026, month: 11, day: 17, hour: 10)
    ))
    let lowBlock = TimeBlock(taskID: low.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 9, minute: 30),
        utcDate(year: 2026, month: 11, day: 17, hour: 10, minute: 30)
    ))
    let period = try interval(start, end)
    let proposal = try PlanningEngine().plan(input(
        period: period,
        available: [period],
        tasks: [high, low],
        blocks: [highBlock, lowBlock]
    ))

    #expect(proposal.unscheduledTasks == [UnscheduledTask(
        taskID: low.id,
        reason: .deadlineCannotBeMet
    )])
    #expect(proposal.remainingConflicts.count == 1)
}

@Test func planningEngineConsolidatesMultipleExistingBlocksAndListsReplacedIDs() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 12)
    let task = Task(title: "Split old schedule", estimatedDuration: .seconds(3_600), schedulingPolicy: .flexible)
    let firstBlock = TimeBlock(taskID: task.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 9),
        utcDate(year: 2026, month: 11, day: 17, hour: 9, minute: 30)
    ))
    let secondBlock = TimeBlock(taskID: task.id, interval: try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 10),
        utcDate(year: 2026, month: 11, day: 17, hour: 10, minute: 30)
    ))
    let proposal = try PlanningEngine().plan(input(
        period: interval(start, end),
        available: [interval(start, end)],
        tasks: [task],
        blocks: [firstBlock, secondBlock]
    ))

    let expectedReplacedIDs = [firstBlock.id, secondBlock.id].sorted(by: { (lhs: TimeBlockID, rhs: TimeBlockID) in
        lhs.rawValue.uuidString < rhs.rawValue.uuidString
    })
    #expect(proposal.replacedTimeBlocks == expectedReplacedIDs)
    #expect(proposal.newTimeBlocks.count == 1)
    let expectedInterval = try interval(
        utcDate(year: 2026, month: 11, day: 17, hour: 9),
        utcDate(year: 2026, month: 11, day: 17, hour: 10)
    )
    #expect(proposal.newTimeBlocks.first?.interval == expectedInterval)
    #expect(proposal.retainedTimeBlocks.isEmpty)
}

@Test func planningEnginePreservesAllBlocksWhenConsolidationFails() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 12)
    let task = Task(title: "Cannot consolidate", estimatedDuration: .seconds(14_400), schedulingPolicy: .flexible)
    let blocks = [
        TimeBlock(taskID: task.id, interval: try interval(
            utcDate(year: 2026, month: 11, day: 17, hour: 9),
            utcDate(year: 2026, month: 11, day: 17, hour: 9, minute: 30)
        )),
        TimeBlock(taskID: task.id, interval: try interval(
            utcDate(year: 2026, month: 11, day: 17, hour: 10),
            utcDate(year: 2026, month: 11, day: 17, hour: 10, minute: 30)
        ))
    ]
    let proposal = try PlanningEngine().plan(input(
        period: interval(start, end),
        available: [interval(start, end)],
        tasks: [task],
        blocks: blocks
    ))

    let expectedRetainedBlocks = blocks.sorted(by: { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString })
    #expect(proposal.retainedTimeBlocks == expectedRetainedBlocks)
    #expect(proposal.replacedTimeBlocks.isEmpty)
    #expect(proposal.newTimeBlocks.isEmpty)
    #expect(proposal.unscheduledTasks == [UnscheduledTask(taskID: task.id, reason: .insufficientAvailableTime)])
}

@Test func planningEngineReportsMissingDurationOnlyWhenPlacementIsNeeded() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 10)
    let task = Task(title: "Needs a block", schedulingPolicy: .flexible)
    let proposal = try PlanningEngine().plan(input(
        period: interval(start, end),
        available: [interval(start, end)],
        tasks: [task]
    ))

    #expect(proposal.unscheduledTasks == [.init(taskID: task.id, reason: .missingEstimatedDuration)])
}

@Test func planningEngineRejectsNonGregorianCalendar() throws {
    let start = try utcDate(year: 2026, month: 11, day: 17, hour: 9)
    let end = try utcDate(year: 2026, month: 11, day: 17, hour: 10)
    let period = try interval(start, end)
    var hebrew = Calendar(identifier: .hebrew)
    hebrew.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt

    #expect(throws: PlanningError.calendarMustBeGregorian) {
        try PlanningEngine().plan(PlanningInput(
            planningPeriod: period,
            availableIntervals: [period],
            tasks: [],
            timeBlocks: [],
            calendar: hebrew
        ))
    }
}

private func input(
    period: ScheduledInterval,
    available: [ScheduledInterval],
    tasks: [Task],
    blocks: [TimeBlock] = [],
    calendar: Calendar = gregorianCalendar()
) -> PlanningInput {
    PlanningInput(
        planningPeriod: period,
        availableIntervals: available,
        tasks: tasks,
        timeBlocks: blocks,
        calendar: calendar
    )
}

private func interval(_ start: Date, _ end: Date) throws -> ScheduledInterval {
    try ScheduledInterval(start: start, end: end)
}

private func utcDate(year: Int, month: Int, day: Int, hour: Int = 0, minute: Int = 0) throws -> Date {
    let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    return try #require(gregorianCalendar().date(from: components))
}

private func gregorianCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
    return calendar
}

private func uuid(_ lastByte: UInt8) -> UUID {
    UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, lastByte))
}
