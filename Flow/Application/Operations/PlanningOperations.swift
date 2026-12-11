import Foundation

struct PlanningRequest: Sendable {
    let planningPeriod: ScheduledInterval
    let availableIntervals: [ScheduledInterval]
    let calendar: Calendar
}

struct PlanProposalReview: Sendable {
    let request: PlanningRequest
    let proposal: PlanProposal
    let expectedState: ExpectedPlanningState
}

enum ProposalValidationError: Error, Equatable, Sendable {
    case proposalDoesNotMatchCurrentPlan
    case remainingConflicts
}

enum StaleProposalError: Error, Equatable, Sendable {
    case planningStateChanged
}

struct PlanningOperations: Sendable {
    private let repository: any TaskRepository
    private let engine: PlanningEngine

    init(repository: any TaskRepository, engine: PlanningEngine = PlanningEngine()) {
        self.repository = repository
        self.engine = engine
    }

    func generateProposal(for date: CalendarDate, calendar: Calendar) async throws -> PlanProposalReview {
        guard calendar.identifier == .gregorian else {
            throw PlanningRequestError.calendarMustBeGregorian
        }
        guard let planningPeriod = PlanningDateMath.dayInterval(for: date, calendar: calendar) else {
            throw PlanningRequestError.dateCannotBeResolved
        }
        return try await generateProposal(for: PlanningRequest(
            planningPeriod: planningPeriod,
            availableIntervals: [planningPeriod],
            calendar: calendar
        ))
    }

    func generateProposal(for request: PlanningRequest) async throws -> PlanProposalReview {
        let data = try await repository.planningData()
        let expectedState = ExpectedPlanningState(data: data, planningPeriod: request.planningPeriod)
        let proposal = try engine.plan(input(from: data, request: request))
        return PlanProposalReview(request: request, proposal: proposal, expectedState: expectedState)
    }

    func acceptProposal(_ review: PlanProposalReview) async throws {
        let currentData = try await repository.planningData()
        guard review.expectedState.matches(currentData, planningPeriod: review.request.planningPeriod) else {
            throw StaleProposalError.planningStateChanged
        }

        let currentProposal = try engine.plan(input(from: currentData, request: review.request))
        guard proposalsMatch(review.proposal, currentProposal) else {
            throw ProposalValidationError.proposalDoesNotMatchCurrentPlan
        }
        guard review.proposal.remainingConflicts.isEmpty else {
            throw ProposalValidationError.remainingConflicts
        }

        let batch = makeBatch(from: review.proposal, request: review.request, expectedState: review.expectedState)
        do {
            try await repository.applyScheduleChanges(batch)
        } catch RepositoryError.expectedPlanningStateMismatch {
            throw StaleProposalError.planningStateChanged
        }
    }

    private func input(from data: PlanningRepositoryData, request: PlanningRequest) -> PlanningInput {
        PlanningInput(
            planningPeriod: request.planningPeriod,
            availableIntervals: request.availableIntervals,
            tasks: data.tasks,
            timeBlocks: data.timeBlocks,
            calendar: request.calendar
        )
    }

    private func makeBatch(
        from proposal: PlanProposal,
        request: PlanningRequest,
        expectedState: ExpectedPlanningState
    ) -> ScheduleChangeBatch {
        ScheduleChangeBatch(
            planningPeriod: request.planningPeriod,
            expectedState: expectedState,
            updatedTimeBlocks: proposal.movedTimeBlocks.map {
                TimeBlock(id: $0.id, taskID: $0.taskID, interval: $0.proposedInterval)
            },
            deletedTimeBlockIDs: proposal.replacedTimeBlocks,
            insertedTimeBlocks: proposal.newTimeBlocks.map {
                TimeBlock(taskID: $0.taskID, interval: $0.interval)
            }
        )
    }

    private func proposalsMatch(_ lhs: PlanProposal, _ rhs: PlanProposal) -> Bool {
        sameTimeBlocks(lhs.retainedTimeBlocks, rhs.retainedTimeBlocks)
            && sameMovedBlocks(lhs.movedTimeBlocks, rhs.movedTimeBlocks)
            && lhs.replacedTimeBlocks == rhs.replacedTimeBlocks
            && lhs.newTimeBlocks == rhs.newTimeBlocks
            && lhs.originalConflicts == rhs.originalConflicts
            && lhs.remainingConflicts == rhs.remainingConflicts
            && lhs.unscheduledTasks == rhs.unscheduledTasks
    }

    private func sameTimeBlocks(_ lhs: [TimeBlock], _ rhs: [TimeBlock]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { left, right in
            left.id == right.id && left.taskID == right.taskID && left.interval == right.interval
        }
    }

    private func sameMovedBlocks(_ lhs: [MovedTimeBlock], _ rhs: [MovedTimeBlock]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { left, right in
            left.id == right.id
                && left.taskID == right.taskID
                && left.originalInterval == right.originalInterval
                && left.proposedInterval == right.proposedInterval
        }
    }
}

enum PlanningRequestError: Error, Equatable, Sendable {
    case calendarMustBeGregorian
    case dateCannotBeResolved
}
