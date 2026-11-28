import Foundation

struct TimeBlockOperations: Sendable {
    private let repository: any TaskRepository

    init(repository: any TaskRepository) {
        self.repository = repository
    }

    func createTimeBlock(taskID: TaskID, interval: ScheduledInterval) async throws -> TimeBlock {
        let timeBlock = TimeBlock(taskID: taskID, interval: interval)
        try await repository.save(timeBlock)
        return timeBlock
    }

    func timeBlocks(for taskID: TaskID) async throws -> [TimeBlock] {
        try await repository.timeBlocks(for: taskID)
    }

    func updateTimeBlock(_ timeBlock: TimeBlock) async throws {
        let existingBlocks = try await repository.timeBlocks(for: timeBlock.taskID)
        guard existingBlocks.contains(where: { $0.id == timeBlock.id }) else {
            throw RepositoryError.timeBlockNotFound(timeBlock.id)
        }
        try await repository.save(timeBlock)
    }

    func deleteTimeBlock(id: TimeBlockID) async throws {
        try await repository.deleteTimeBlock(id: id)
    }
}
