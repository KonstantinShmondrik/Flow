import Foundation

struct PlanningRepositoryData: Sendable {
    let tasks: [Task]
    let timeBlocks: [TimeBlock]
}

struct ExpectedPlanningState: Sendable {
    let candidateTasks: [Task]
    let relatedTasks: [Task]
    let relevantTimeBlocks: [TimeBlock]
    let boundaryTaskBlockCounts: [TaskID: Int]

    var candidateTaskIDs: Set<TaskID> {
        Set(candidateTasks.map(\.id))
    }

    init(data: PlanningRepositoryData, planningPeriod: ScheduledInterval) {
        let candidates = data.tasks
            .filter { !$0.isCompleted && $0.schedulingPolicy == .flexible }
            .sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }
        let candidateIDs = Set(candidates.map(\.id))
        let relevantBlocks = data.timeBlocks
            .filter { PlanningDateMath.intersection($0.interval, planningPeriod) != nil }
            .sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }
        let boundaryTaskIDs = Set(relevantBlocks.compactMap { block in
            candidateIDs.contains(block.taskID)
                && PlanningDateMath.crossesPeriodBoundary(block.interval, period: planningPeriod)
                ? block.taskID : nil
        })

        let relatedTaskIDs = candidateIDs.union(relevantBlocks.map(\.taskID))
        let relatedTasks = data.tasks
            .filter { relatedTaskIDs.contains($0.id) }
            .sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }

        var boundaryCounts: [TaskID: Int] = [:]
        for taskID in boundaryTaskIDs {
            boundaryCounts[taskID] = data.timeBlocks.filter { $0.taskID == taskID }.count
        }

        candidateTasks = candidates
        self.relatedTasks = relatedTasks
        relevantTimeBlocks = relevantBlocks
        boundaryTaskBlockCounts = boundaryCounts
    }

    func matches(_ data: PlanningRepositoryData, planningPeriod: ScheduledInterval) -> Bool {
        let current = ExpectedPlanningState(data: data, planningPeriod: planningPeriod)
        guard candidateTaskIDs == current.candidateTaskIDs,
              sameTasks(candidateTasks, current.candidateTasks, candidate: true),
              sameTasks(relatedTasks, current.relatedTasks, candidateIDs: candidateTaskIDs),
              sameTimeBlocks(relevantTimeBlocks, current.relevantTimeBlocks),
              boundaryTaskBlockCounts == current.boundaryTaskBlockCounts
        else {
            return false
        }

        return true
    }

    private func sameTasks(
        _ lhs: [Task],
        _ rhs: [Task],
        candidate: Bool
    ) -> Bool {
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { left, right in
            guard left.id == right.id else { return false }
            if candidate {
                return samePlanningValues(left, right)
            }
            return sameOwnershipValues(left, right)
        }
    }

    private func sameTasks(
        _ lhs: [Task],
        _ rhs: [Task],
        candidateIDs: Set<TaskID>
    ) -> Bool {
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { left, right in
            guard left.id == right.id else { return false }
            return candidateIDs.contains(left.id)
                ? samePlanningValues(left, right)
                : sameOwnershipValues(left, right)
        }
    }

    private func samePlanningValues(_ lhs: Task, _ rhs: Task) -> Bool {
        lhs.id == rhs.id
            && lhs.isCompleted == rhs.isCompleted
            && lhs.schedulingPolicy == rhs.schedulingPolicy
            && lhs.priority == rhs.priority
            && lhs.dueDate == rhs.dueDate
            && lhs.preferredTime?.date == rhs.preferredTime?.date
            && lhs.estimatedDuration == rhs.estimatedDuration
    }

    private func sameOwnershipValues(_ lhs: Task, _ rhs: Task) -> Bool {
        lhs.id == rhs.id
            && lhs.isCompleted == rhs.isCompleted
            && lhs.schedulingPolicy == rhs.schedulingPolicy
    }

    private func sameTimeBlocks(_ lhs: [TimeBlock], _ rhs: [TimeBlock]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        return zip(lhs, rhs).allSatisfy { left, right in
            left.id == right.id && left.taskID == right.taskID && left.interval == right.interval
        }
    }
}

struct ScheduleChangeBatch: Sendable {
    let planningPeriod: ScheduledInterval
    let expectedState: ExpectedPlanningState
    let updatedTimeBlocks: [TimeBlock]
    let deletedTimeBlockIDs: [TimeBlockID]
    let insertedTimeBlocks: [TimeBlock]
}

protocol TaskRepository: Sendable {
    func task(for id: TaskID) async throws -> Task?
    func tasks() async throws -> [Task]
    func save(_ task: Task) async throws
    func deleteTask(id: TaskID) async throws

    func timeBlocks(for taskID: TaskID) async throws -> [TimeBlock]
    func save(_ timeBlock: TimeBlock) async throws
    func deleteTimeBlock(id: TimeBlockID) async throws

    func planningData() async throws -> PlanningRepositoryData
    func applyScheduleChanges(_ batch: ScheduleChangeBatch) async throws
}

protocol ProjectRepository: Sendable {
    func project(for id: ProjectID) async throws -> Project?
    func projects() async throws -> [Project]
    func save(_ project: Project) async throws
    func deleteProject(id: ProjectID) async throws
}

enum RepositoryError: Error, Equatable, Sendable {
    case taskNotFound(TaskID)
    case projectNotFound(ProjectID)
    case timeBlockNotFound(TimeBlockID)
    case projectHasTasks(ProjectID)
    case timeBlockTaskMismatch
    case expectedPlanningStateMismatch
    case invalidScheduleChange
    case invalidStoredData
    case persistenceFailure
}
