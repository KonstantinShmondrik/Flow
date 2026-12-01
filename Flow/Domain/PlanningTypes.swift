import Foundation

struct PlanningInput: Sendable {
    let planningPeriod: ScheduledInterval
    let availableIntervals: [ScheduledInterval]
    let tasks: [Task]
    let timeBlocks: [TimeBlock]
    let calendar: Calendar
}

struct ProposedTimeBlock: Equatable, Sendable {
    let taskID: TaskID
    let interval: ScheduledInterval
}

struct MovedTimeBlock: Equatable, Sendable {
    let id: TimeBlockID
    let taskID: TaskID
    let originalInterval: ScheduledInterval
    let proposedInterval: ScheduledInterval
}

enum PlanningBlockReference: Equatable, Hashable, Sendable {
    case existing(TimeBlockID)
    case proposed(TaskID)
}

struct PlanningConflict: Equatable, Sendable {
    let firstBlock: PlanningBlockReference
    let secondBlock: PlanningBlockReference
    let overlap: ScheduledInterval
}

enum UnscheduledReason: Equatable, Sendable {
    case missingEstimatedDuration
    case invalidEstimatedDuration
    case insufficientAvailableTime
    case deadlineCannotBeMet
    case existingBlockCrossesPlanningPeriod
}

struct UnscheduledTask: Equatable, Sendable {
    let taskID: TaskID
    let reason: UnscheduledReason
}

struct PlanProposal: Equatable, Sendable {
    let retainedTimeBlocks: [TimeBlock]
    /// Blocks outside the planning period. Applying the proposal must preserve these unchanged.
    let preservedTimeBlocksOutsidePlanningPeriod: [TimeBlock]
    let movedTimeBlocks: [MovedTimeBlock]
    let replacedTimeBlocks: [TimeBlockID]
    let newTimeBlocks: [ProposedTimeBlock]
    let originalConflicts: [PlanningConflict]
    let remainingConflicts: [PlanningConflict]
    let unscheduledTasks: [UnscheduledTask]
}

enum PlanningError: Error, Equatable, Sendable {
    case calendarMustBeGregorian
    case duplicateTaskID(TaskID)
    case duplicateTimeBlockID(TimeBlockID)
    case missingTaskForTimeBlock(TaskID)
}
