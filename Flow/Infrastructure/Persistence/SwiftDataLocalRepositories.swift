import Foundation
import SwiftData

@ModelActor
actor SwiftDataLocalRepositories: TaskRepository, ProjectRepository {
    func task(for id: TaskID) async throws -> Task? {
        try withRepositoryErrors {
            guard let model = try taskModel(for: id) else { return nil }
            return try model.toDomain()
        }
    }

    func tasks() async throws -> [Task] {
        try withRepositoryErrors {
            try modelContext.fetch(FetchDescriptor<TaskPersistenceModel>()).map { try $0.toDomain() }
        }
    }

    func planningData() async throws -> PlanningRepositoryData {
        try withRepositoryErrors(planningDataValue)
    }

    func save(_ task: Task) async throws {
        try withRepositoryErrors {
            let project = try task.projectID.map { id in
                guard let model = try projectModel(for: id) else {
                    throw RepositoryError.projectNotFound(id)
                }
                return model
            }

            if let existing = try taskModel(for: task.id) {
                existing.update(from: task, project: project)
            } else {
                modelContext.insert(try TaskPersistenceModel(task: task, project: project))
            }
            try modelContext.save()
        }
    }

    func deleteTask(id: TaskID) async throws {
        try withRepositoryErrors {
            guard let model = try taskModel(for: id) else {
                throw RepositoryError.taskNotFound(id)
            }
            modelContext.delete(model)
            try modelContext.save()
        }
    }

    func timeBlocks(for taskID: TaskID) async throws -> [TimeBlock] {
        try withRepositoryErrors {
            guard let task = try taskModel(for: taskID) else {
                throw RepositoryError.taskNotFound(taskID)
            }
            return try task.timeBlocks.map { try $0.toDomain() }
        }
    }

    func save(_ timeBlock: TimeBlock) async throws {
        try withRepositoryErrors {
            guard let task = try taskModel(for: timeBlock.taskID) else {
                throw RepositoryError.taskNotFound(timeBlock.taskID)
            }

            if let existing = try timeBlockModel(for: timeBlock.id) {
                guard existing.task.id == timeBlock.taskID.rawValue else {
                    throw RepositoryError.timeBlockTaskMismatch
                }
                existing.start = timeBlock.interval.start
                existing.end = timeBlock.interval.end
            } else {
                modelContext.insert(try TimeBlockPersistenceModel(timeBlock: timeBlock, task: task))
            }
            try modelContext.save()
        }
    }

    func deleteTimeBlock(id: TimeBlockID) async throws {
        try withRepositoryErrors {
            guard let model = try timeBlockModel(for: id) else {
                throw RepositoryError.timeBlockNotFound(id)
            }
            modelContext.delete(model)
            try modelContext.save()
        }
    }

    func applyScheduleChanges(_ batch: ScheduleChangeBatch) async throws {
        modelContext.autosaveEnabled = false
        do {
            try modelContext.transaction {
                let prepared = try prepareScheduleChanges(batch)
                stageScheduleChanges(prepared)
            }
        } catch let error as RepositoryError {
            modelContext.rollback()
            throw error
        } catch is PersistenceMappingError {
            modelContext.rollback()
            throw RepositoryError.invalidStoredData
        } catch {
            modelContext.rollback()
            throw RepositoryError.persistenceFailure
        }
    }

    func project(for id: ProjectID) async throws -> Project? {
        try withRepositoryErrors {
            try projectModel(for: id)?.domainValue
        }
    }

    func projects() async throws -> [Project] {
        try withRepositoryErrors {
            try modelContext.fetch(FetchDescriptor<ProjectPersistenceModel>()).map(\.domainValue)
        }
    }

    func save(_ project: Project) async throws {
        try withRepositoryErrors {
            if let existing = try projectModel(for: project.id) {
                existing.name = project.name
            } else {
                modelContext.insert(ProjectPersistenceModel(project: project))
            }
            try modelContext.save()
        }
    }

    func deleteProject(id: ProjectID) async throws {
        try withRepositoryErrors {
            guard let model = try projectModel(for: id) else {
                throw RepositoryError.projectNotFound(id)
            }
            guard model.tasks.isEmpty else {
                throw RepositoryError.projectHasTasks(id)
            }
            modelContext.delete(model)
            try modelContext.save()
        }
    }

    private func taskModel(for id: TaskID) throws -> TaskPersistenceModel? {
        let rawID = id.rawValue
        var descriptor = FetchDescriptor<TaskPersistenceModel>(predicate: #Predicate { $0.id == rawID })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    private func projectModel(for id: ProjectID) throws -> ProjectPersistenceModel? {
        let rawID = id.rawValue
        var descriptor = FetchDescriptor<ProjectPersistenceModel>(predicate: #Predicate { $0.id == rawID })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    private func timeBlockModel(for id: TimeBlockID) throws -> TimeBlockPersistenceModel? {
        let rawID = id.rawValue
        var descriptor = FetchDescriptor<TimeBlockPersistenceModel>(predicate: #Predicate { $0.id == rawID })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    private func planningDataValue() throws -> PlanningRepositoryData {
        let tasks = try modelContext.fetch(FetchDescriptor<TaskPersistenceModel>()).map { try $0.toDomain() }
        let timeBlocks = try modelContext.fetch(FetchDescriptor<TimeBlockPersistenceModel>()).map { try $0.toDomain() }
        return PlanningRepositoryData(tasks: tasks, timeBlocks: timeBlocks)
    }

    private func isWithinPlanningPeriod(_ interval: ScheduledInterval, _ period: ScheduledInterval) -> Bool {
        period.start <= interval.start && interval.end <= period.end
    }

    private func withRepositoryErrors<T>(_ operation: () throws -> T) throws -> T {
        do {
            return try operation()
        } catch let error as RepositoryError {
            modelContext.rollback()
            throw error
        } catch is PersistenceMappingError {
            modelContext.rollback()
            throw RepositoryError.invalidStoredData
        } catch {
            modelContext.rollback()
            throw RepositoryError.persistenceFailure
        }
    }
}

private struct PreparedScheduleChanges {
    let updates: [(TimeBlockPersistenceModel, ScheduledInterval)]
    let deletions: [TimeBlockPersistenceModel]
    let insertions: [TimeBlockPersistenceModel]
}

private extension SwiftDataLocalRepositories {
    func prepareScheduleChanges(_ batch: ScheduleChangeBatch) throws -> PreparedScheduleChanges {
        let currentData = try planningDataValue()
        guard batch.expectedState.matches(currentData, planningPeriod: batch.planningPeriod) else {
            throw RepositoryError.expectedPlanningStateMismatch
        }

        let tasks = try modelContext.fetch(FetchDescriptor<TaskPersistenceModel>())
        let tasksByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let blockModels = try modelContext.fetch(FetchDescriptor<TimeBlockPersistenceModel>())
        let blocksByID = Dictionary(blockModels.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let currentBlocksByID = Dictionary(
            currentData.timeBlocks.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        try validateScheduleChangeIDs(batch)
        return PreparedScheduleChanges(
            updates: try preparedUpdates(batch, current: currentBlocksByID, persisted: blocksByID),
            deletions: try preparedDeletions(batch, current: currentBlocksByID, persisted: blocksByID),
            insertions: try preparedInsertions(batch, tasks: tasksByID, persisted: blocksByID)
        )
    }

    func validateScheduleChangeIDs(_ batch: ScheduleChangeBatch) throws {
        let updateIDs = batch.updatedTimeBlocks.map(\.id)
        let deleteIDs = batch.deletedTimeBlockIDs
        let insertIDs = batch.insertedTimeBlocks.map(\.id)
        guard Set(updateIDs).count == updateIDs.count,
              Set(deleteIDs).count == deleteIDs.count,
              Set(insertIDs).count == insertIDs.count,
              Set(updateIDs).isDisjoint(with: deleteIDs),
              Set(updateIDs).isDisjoint(with: insertIDs),
              Set(deleteIDs).isDisjoint(with: insertIDs)
        else {
            throw RepositoryError.invalidScheduleChange
        }
    }

    func preparedUpdates(
        _ batch: ScheduleChangeBatch,
        current: [TimeBlockID: TimeBlock],
        persisted: [UUID: TimeBlockPersistenceModel]
    ) throws -> [(TimeBlockPersistenceModel, ScheduledInterval)] {
        try batch.updatedTimeBlocks.map { update in
            guard let existing = current[update.id],
                  existing.taskID == update.taskID,
                  isWithinPlanningPeriod(existing.interval, batch.planningPeriod),
                  isWithinPlanningPeriod(update.interval, batch.planningPeriod),
                  let model = persisted[update.id.rawValue],
                  model.task.id == update.taskID.rawValue
            else {
                throw RepositoryError.invalidScheduleChange
            }
            return (model, update.interval)
        }
    }

    func preparedDeletions(
        _ batch: ScheduleChangeBatch,
        current: [TimeBlockID: TimeBlock],
        persisted: [UUID: TimeBlockPersistenceModel]
    ) throws -> [TimeBlockPersistenceModel] {
        try batch.deletedTimeBlockIDs.map { id in
            guard let existing = current[id],
                  isWithinPlanningPeriod(existing.interval, batch.planningPeriod),
                  let model = persisted[id.rawValue]
            else {
                throw RepositoryError.invalidScheduleChange
            }
            return model
        }
    }

    func preparedInsertions(
        _ batch: ScheduleChangeBatch,
        tasks: [UUID: TaskPersistenceModel],
        persisted: [UUID: TimeBlockPersistenceModel]
    ) throws -> [TimeBlockPersistenceModel] {
        var insertions: [TimeBlockPersistenceModel] = []
        for timeBlock in batch.insertedTimeBlocks {
            guard isWithinPlanningPeriod(timeBlock.interval, batch.planningPeriod),
                  persisted[timeBlock.id.rawValue] == nil,
                  let task = tasks[timeBlock.taskID.rawValue]
            else {
                throw RepositoryError.invalidScheduleChange
            }
            insertions.append(try TimeBlockPersistenceModel(timeBlock: timeBlock, task: task))
        }
        return insertions
    }

    func stageScheduleChanges(_ changes: PreparedScheduleChanges) {
        for (model, interval) in changes.updates {
            model.start = interval.start
            model.end = interval.end
        }
        changes.deletions.forEach(modelContext.delete)
        changes.insertions.forEach(modelContext.insert)
    }
}
