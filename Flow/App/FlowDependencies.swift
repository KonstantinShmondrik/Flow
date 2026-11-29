import SwiftData

struct FlowDependencies: Sendable {
    let taskOperations: TaskOperations
    let projectOperations: ProjectOperations
    let timeBlockOperations: TimeBlockOperations
    let dailyPlanOperations: DailyPlanOperations

    init() throws {
        self.init(modelContainer: try FlowPersistence.makeContainer())
    }

    init(modelContainer: ModelContainer) {
        let repository = SwiftDataLocalRepositories(modelContainer: modelContainer)

        taskOperations = TaskOperations(repository: repository)
        projectOperations = ProjectOperations(
            projectRepository: repository,
            taskRepository: repository
        )
        timeBlockOperations = TimeBlockOperations(repository: repository)
        dailyPlanOperations = DailyPlanOperations(repository: repository)
    }
}
