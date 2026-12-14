import Foundation

struct TaskOperations: Sendable {
    private let repository: any TaskRepository

    init(repository: any TaskRepository) {
        self.repository = repository
    }

    func createTask(
        title: String,
        projectID: ProjectID? = nil,
        planningDate: CalendarDate? = nil,
        dueDate: CalendarDate? = nil,
        preferredTime: PreferredTime? = nil,
        priority: TaskPriority? = nil,
        estimatedDuration: Duration? = nil,
        notes: String? = nil,
        schedulingPolicy: SchedulingPolicy = .flexible
    ) async throws -> Task {
        let task = Task(
            title: title,
            projectID: projectID,
            planningDate: planningDate,
            dueDate: dueDate,
            preferredTime: preferredTime,
            priority: priority,
            estimatedDuration: estimatedDuration,
            notes: notes,
            schedulingPolicy: schedulingPolicy
        )
        try await repository.save(task)
        return task
    }

    func task(for id: TaskID) async throws -> Task? {
        try await repository.task(for: id)
    }

    func tasks() async throws -> [Task] {
        try await repository.tasks()
    }

    func updateTask(_ task: Task) async throws {
        guard try await repository.task(for: task.id) != nil else {
            throw RepositoryError.taskNotFound(task.id)
        }
        try await repository.save(task)
    }

    func setCompletion(of taskID: TaskID, to isCompleted: Bool) async throws {
        guard var task = try await repository.task(for: taskID) else {
            throw RepositoryError.taskNotFound(taskID)
        }
        task.isCompleted = isCompleted
        try await repository.save(task)
    }

    func deleteTask(id: TaskID) async throws {
        try await repository.deleteTask(id: id)
    }
}
