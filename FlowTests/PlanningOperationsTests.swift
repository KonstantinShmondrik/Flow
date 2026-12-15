import Foundation
import Testing
@testable import Flow

@Test func planningProposalGenerationAndRejectionDoNotPersistChanges() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let task = try await taskOperations.createTask(
        title: "Schedule a call",
        estimatedDuration: .seconds(1_800)
    )
    let operations = PlanningOperations(repository: repository)
    let request = try planningRequest(hourStart: 9, hourEnd: 11, availableStart: 9, availableEnd: 11)

    let review = try await operations.generateProposal(for: request)

    #expect(review.proposal.newTimeBlocks.count == 1)
    #expect(try await repository.timeBlocks(for: task.id).isEmpty)
    // Rejecting is intentionally dropping the value instead of calling an operation that writes state.
    _ = review
    #expect(try await repository.timeBlocks(for: task.id).isEmpty)
}

@Test func planningOperationsUsesTheFullGregorianLocalDayAsPlanningWindow() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let date = try CalendarDate(year: 2026, month: 3, day: 8)

    let review = try await PlanningOperations(repository: repository)
        .generateProposal(for: date, calendar: calendar)
    let expectedDay = try #require(PlanningDateMath.dayInterval(for: date, calendar: calendar))

    #expect(review.request.planningPeriod.start == expectedDay.start)
    #expect(review.request.planningPeriod.end == expectedDay.end)
    #expect(review.request.availableIntervals == [review.request.planningPeriod])
    #expect(review.request.planningPeriod.end.timeIntervalSince(review.request.planningPeriod.start) == 23 * 60 * 60)
}

@Test func planningOperationsAcceptPartialProposalAndApplyMixedChangesInOneBatch() async throws {
    let fixture = try await MixedScheduleFixture.make()
    let review = try await fixture.operations.generateProposal(for: fixture.request)
    expectMixedProposal(review.proposal, fixture: fixture)
    try await fixture.operations.acceptProposal(review)
    try await expectMixedScheduleApplied(
        fixture: fixture,
        proposedInterval: review.proposal.movedTimeBlocks[0].proposedInterval
    )
}

private func expectMixedScheduleApplied(
    fixture: MixedScheduleFixture,
    proposedInterval: ScheduledInterval
) async throws {
    let restoredMoving = try #require(await fixture.repository.timeBlocks(for: fixture.movingTask.id).first)
    #expect(restoredMoving.id == fixture.movingBlock.id)
    #expect(restoredMoving.taskID == fixture.movingTask.id)
    #expect(restoredMoving.interval == proposedInterval)
    let restoredConsolidated = try #require(
        await fixture.repository.timeBlocks(for: fixture.consolidatingTask.id).first
    )
    #expect(fixture.replacedBlocks.allSatisfy { $0.id != restoredConsolidated.id })
    #expect(try await fixture.repository.timeBlocks(for: fixture.consolidatingTask.id).count == 1)
    #expect(try await fixture.repository.timeBlocks(for: fixture.unscheduledTask.id).isEmpty)
    #expect(try await fixture.repository.timeBlocks(for: fixture.fixedTask.id) == [fixture.fixedBlock])
    #expect(
        try await fixture.repository.timeBlocks(for: fixture.outsideTask.id) == [fixture.outsideBlock]
    )
}

private func expectMixedProposal(_ proposal: PlanProposal, fixture: MixedScheduleFixture) {
    #expect(proposal.movedTimeBlocks.map(\.id) == [fixture.movingBlock.id])
    #expect(proposal.replacedTimeBlocks == fixture.replacedBlocks.map(\.id).sorted {
        $0.rawValue.uuidString < $1.rawValue.uuidString
    })
    #expect(proposal.newTimeBlocks.count == 1)
    #expect(proposal.unscheduledTasks == [.init(taskID: fixture.unscheduledTask.id, reason: .missingEstimatedDuration)])
    #expect(proposal.remainingConflicts.isEmpty)
}

private struct MixedScheduleFixture {
    let repository: SwiftDataLocalRepositories
    let operations: PlanningOperations
    let request: PlanningRequest
    let fixedTask: Task
    let movingTask: Task
    let consolidatingTask: Task
    let unscheduledTask: Task
    let outsideTask: Task
    let movingBlock: TimeBlock
    let replacedBlocks: [TimeBlock]
    let fixedBlock: TimeBlock
    let outsideBlock: TimeBlock

    static func make() async throws -> MixedScheduleFixture {
        let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
        let repository = SwiftDataLocalRepositories(modelContainer: container)
        let taskOperations = TaskOperations(repository: repository)
        let timeBlockOperations = TimeBlockOperations(repository: repository)
        let fixedTask = try await taskOperations.createTask(title: "Fixed appointment", schedulingPolicy: .fixed)
        let movingTask = try await taskOperations.createTask(
            title: "Move this task",
            priority: .high,
            estimatedDuration: .seconds(1_800)
        )
        let consolidatingTask = try await taskOperations.createTask(
            title: "Consolidate these blocks",
            priority: .low,
            estimatedDuration: .seconds(3_600)
        )
        let unscheduledTask = try await taskOperations.createTask(title: "No duration")
        let fixedBlock = try await timeBlockOperations.createTimeBlock(
            taskID: fixedTask.id,
            interval: try testInterval(hour: 9, minute: 0, toHour: 10, minute: 0)
        )
        let movingBlock = try await timeBlockOperations.createTimeBlock(
            taskID: movingTask.id,
            interval: try testInterval(hour: 9, minute: 15, toHour: 9, minute: 45)
        )
        let first = try await timeBlockOperations.createTimeBlock(
            taskID: consolidatingTask.id,
            interval: try testInterval(hour: 10, minute: 30, toHour: 11, minute: 0)
        )
        let second = try await timeBlockOperations.createTimeBlock(
            taskID: consolidatingTask.id,
            interval: try testInterval(hour: 11, minute: 15, toHour: 11, minute: 45)
        )
        let outsideTask = try await taskOperations.createTask(title: "Outside task", schedulingPolicy: .fixed)
        let outsideBlock = try await timeBlockOperations.createTimeBlock(
            taskID: outsideTask.id,
            interval: try testInterval(hour: 7, minute: 0, toHour: 8, minute: 0)
        )
        return MixedScheduleFixture(
            repository: repository,
            operations: PlanningOperations(repository: repository),
            request: try planningRequest(hourStart: 9, hourEnd: 12, availableStart: 9, availableEnd: 12),
            fixedTask: fixedTask,
            movingTask: movingTask,
            consolidatingTask: consolidatingTask,
            unscheduledTask: unscheduledTask,
            outsideTask: outsideTask,
            movingBlock: movingBlock,
            replacedBlocks: [first, second],
            fixedBlock: fixedBlock,
            outsideBlock: outsideBlock
        )
    }
}

@Test func planningOperationsRejectNewlyEligibleTaskWithoutWrites() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let initialTask = try await taskOperations.createTask(title: "Initial", estimatedDuration: .seconds(1_800))
    let operations = PlanningOperations(repository: repository)
    let review = try await operations.generateProposal(
        for: planningRequest(hourStart: 9, hourEnd: 11, availableStart: 9, availableEnd: 11)
    )

    _ = try await taskOperations.createTask(title: "Newly eligible", estimatedDuration: .seconds(1_800))

    do {
        try await operations.acceptProposal(review)
        Issue.record("Expected the changed candidate Task ID set to stale the proposal")
    } catch let error as StaleProposalError {
        #expect(error == .planningStateChanged)
    }
    #expect(try await repository.timeBlocks(for: initialTask.id).isEmpty)
}

@Test func planningOperationsIgnoreUnrelatedChangesOutsidePlanningScope() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let plannedTask = try await taskOperations.createTask(title: "Planned", estimatedDuration: .seconds(1_800))
    let operations = PlanningOperations(repository: repository)
    let review = try await operations.generateProposal(
        for: planningRequest(hourStart: 9, hourEnd: 11, availableStart: 9, availableEnd: 11)
    )

    var unrelatedTask = try await taskOperations.createTask(title: "Unrelated", schedulingPolicy: .fixed)
    unrelatedTask.title = "Renamed unrelated task"
    unrelatedTask.notes = "Does not affect scheduling"
    try await taskOperations.updateTask(unrelatedTask)
    let outsideBlock = try await TimeBlockOperations(repository: repository).createTimeBlock(
        taskID: unrelatedTask.id,
        interval: try testInterval(hour: 6, minute: 0, toHour: 7, minute: 0)
    )

    try await operations.acceptProposal(review)

    #expect(try await repository.timeBlocks(for: plannedTask.id).count == 1)
    #expect(try await repository.timeBlocks(for: unrelatedTask.id) == [outsideBlock])
}

@Test func planningOperationsRejectForgedProposalBeforeWriting() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let task = try await TaskOperations(repository: repository).createTask(
        title: "Plan this",
        estimatedDuration: .seconds(1_800)
    )
    let operations = PlanningOperations(repository: repository)
    let review = try await operations.generateProposal(
        for: planningRequest(hourStart: 9, hourEnd: 11, availableStart: 9, availableEnd: 11)
    )
    let invalidProposal = PlanProposal(
        retainedTimeBlocks: review.proposal.retainedTimeBlocks,
        preservedTimeBlocksOutsidePlanningPeriod: review.proposal.preservedTimeBlocksOutsidePlanningPeriod,
        movedTimeBlocks: review.proposal.movedTimeBlocks,
        replacedTimeBlocks: review.proposal.replacedTimeBlocks,
        newTimeBlocks: [],
        originalConflicts: review.proposal.originalConflicts,
        remainingConflicts: review.proposal.remainingConflicts,
        unscheduledTasks: review.proposal.unscheduledTasks
    )
    let forgedReview = PlanProposalReview(
        request: review.request,
        proposal: invalidProposal,
        expectedState: review.expectedState
    )

    do {
        try await operations.acceptProposal(forgedReview)
        Issue.record("Expected the altered proposal to fail validation")
    } catch let error as ProposalValidationError {
        #expect(error == .proposalDoesNotMatchCurrentPlan)
    }
    #expect(try await repository.timeBlocks(for: task.id).isEmpty)
}

@Test func planningOperationsRejectUnresolvedConflictsWithoutWriting() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let timeBlockOperations = TimeBlockOperations(repository: repository)
    let first = try await taskOperations.createTask(title: "First", schedulingPolicy: .fixed)
    let second = try await taskOperations.createTask(title: "Second", schedulingPolicy: .fixed)
    let firstBlock = try await timeBlockOperations.createTimeBlock(
        taskID: first.id,
        interval: try testInterval(hour: 9, minute: 0, toHour: 10, minute: 0)
    )
    let secondBlock = try await timeBlockOperations.createTimeBlock(
        taskID: second.id,
        interval: try testInterval(hour: 9, minute: 30, toHour: 10, minute: 30)
    )
    let operations = PlanningOperations(repository: repository)
    let review = try await operations.generateProposal(
        for: planningRequest(hourStart: 9, hourEnd: 11, availableStart: 9, availableEnd: 11)
    )

    #expect(!review.proposal.remainingConflicts.isEmpty)
    do {
        try await operations.acceptProposal(review)
        Issue.record("Expected a proposal with remaining conflicts to be rejected")
    } catch let error as ProposalValidationError {
        #expect(error == .remainingConflicts)
    }
    #expect(try await repository.timeBlocks(for: first.id) == [firstBlock])
    #expect(try await repository.timeBlocks(for: second.id) == [secondBlock])
}

@Test func scheduleBatchReportsExpectedStateMismatchWithoutApplyingChanges() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let task = try await taskOperations.createTask(title: "Candidate", estimatedDuration: .seconds(1_800))
    let request = try planningRequest(hourStart: 9, hourEnd: 11, availableStart: 9, availableEnd: 11)
    let oldData = try await repository.planningData()
    let oldExpectedState = ExpectedPlanningState(data: oldData, planningPeriod: request.planningPeriod)
    _ = try await taskOperations.createTask(title: "Added candidate", estimatedDuration: .seconds(1_800))
    let insert = TimeBlock(taskID: task.id, interval: try testInterval(hour: 9, minute: 0, toHour: 9, minute: 30))
    let batch = ScheduleChangeBatch(
        planningPeriod: request.planningPeriod,
        expectedState: oldExpectedState,
        updatedTimeBlocks: [],
        deletedTimeBlockIDs: [],
        insertedTimeBlocks: [insert]
    )

    do {
        try await repository.applyScheduleChanges(batch)
        Issue.record("Expected the repository to report an expected-state mismatch")
    } catch let error as RepositoryError {
        #expect(error == .expectedPlanningStateMismatch)
    }
    #expect(try await repository.timeBlocks(for: task.id).isEmpty)
}

@Test func planningOperationsMapRepositoryStateMismatchToStaleProposal() async throws {
    let task = Task(title: "Candidate", estimatedDuration: .seconds(1_800))
    let repository = ExpectedMismatchRepository(data: PlanningRepositoryData(tasks: [task], timeBlocks: []))
    let operations = PlanningOperations(repository: repository)
    let review = try await operations.generateProposal(
        for: planningRequest(hourStart: 9, hourEnd: 11, availableStart: 9, availableEnd: 11)
    )

    do {
        try await operations.acceptProposal(review)
        Issue.record("Expected the repository mismatch to become a stale proposal error")
    } catch let error as StaleProposalError {
        #expect(error == .planningStateChanged)
    }
}

@Test func scheduleBatchValidatesEveryChangeBeforeMutatingExistingBlocks() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let task = try await TaskOperations(repository: repository).createTask(title: "Existing")
    let original = try await TimeBlockOperations(repository: repository).createTimeBlock(
        taskID: task.id,
        interval: try testInterval(hour: 9, minute: 0, toHour: 9, minute: 30)
    )
    let period = try testInterval(hour: 9, minute: 0, toHour: 12, minute: 0)
    let data = try await repository.planningData()
    let batch = ScheduleChangeBatch(
        planningPeriod: period,
        expectedState: ExpectedPlanningState(data: data, planningPeriod: period),
        updatedTimeBlocks: [
            TimeBlock(
                id: original.id,
                taskID: original.taskID,
                interval: try testInterval(hour: 10, minute: 0, toHour: 10, minute: 30)
            )
        ],
        deletedTimeBlockIDs: [],
        insertedTimeBlocks: [
            TimeBlock(
                taskID: TaskID(),
                interval: try testInterval(hour: 11, minute: 0, toHour: 11, minute: 30)
            )
        ]
    )

    do {
        try await repository.applyScheduleChanges(batch)
        Issue.record("Expected the unknown Task reference to invalidate the whole batch")
    } catch let error as RepositoryError {
        #expect(error == .invalidScheduleChange)
    }
    #expect(try await repository.timeBlocks(for: task.id) == [original])
}

private struct ExpectedMismatchRepository: TaskRepository {
    let data: PlanningRepositoryData

    func task(for id: TaskID) async throws -> Task? { nil }
    func tasks() async throws -> [Task] { data.tasks }
    func save(_ task: Task) async throws { throw RepositoryError.persistenceFailure }
    func deleteTask(id: TaskID) async throws { throw RepositoryError.persistenceFailure }
    func timeBlocks(for taskID: TaskID) async throws -> [TimeBlock] { [] }
    func save(_ timeBlock: TimeBlock) async throws { throw RepositoryError.persistenceFailure }
    func deleteTimeBlock(id: TimeBlockID) async throws { throw RepositoryError.persistenceFailure }
    func planningData() async throws -> PlanningRepositoryData { data }

    func applyScheduleChanges(_ batch: ScheduleChangeBatch) async throws {
        throw RepositoryError.expectedPlanningStateMismatch
    }
}

private func planningRequest(
    hourStart: Int,
    hourEnd: Int,
    availableStart: Int,
    availableEnd: Int
) throws -> PlanningRequest {
    PlanningRequest(
        planningPeriod: try testInterval(hour: hourStart, minute: 0, toHour: hourEnd, minute: 0),
        availableIntervals: [try testInterval(hour: availableStart, minute: 0, toHour: availableEnd, minute: 0)],
        calendar: try gregorianUTC()
    )
}

private func testInterval(
    hour startHour: Int,
    minute startMinute: Int,
    toHour endHour: Int,
    minute endMinute: Int
) throws -> ScheduledInterval {
    try ScheduledInterval(
        start: try testDate(hour: startHour, minute: startMinute),
        end: try testDate(hour: endHour, minute: endMinute)
    )
}

private func testDate(hour: Int, minute: Int) throws -> Date {
    var components = DateComponents()
    components.year = 2026
    components.month = 12
    components.day = 1
    components.hour = hour
    components.minute = minute
    return try #require(gregorianUTC().date(from: components))
}

private func gregorianUTC() throws -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    return calendar
}
