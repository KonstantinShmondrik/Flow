import Foundation

struct ProjectOperations: Sendable {
    private let projectRepository: any ProjectRepository
    private let taskRepository: any TaskRepository

    init(projectRepository: any ProjectRepository, taskRepository: any TaskRepository) {
        self.projectRepository = projectRepository
        self.taskRepository = taskRepository
    }

    func createProject(name: String) async throws -> Project {
        let project = Project(name: name)
        try await projectRepository.save(project)
        return project
    }

    func project(for id: ProjectID) async throws -> Project? {
        try await projectRepository.project(for: id)
    }

    func projects() async throws -> [Project] {
        try await projectRepository.projects()
    }

    func updateProject(_ project: Project) async throws {
        guard try await projectRepository.project(for: project.id) != nil else {
            throw RepositoryError.projectNotFound(project.id)
        }
        try await projectRepository.save(project)
    }

    func deleteProject(id: ProjectID) async throws {
        let hasTasks = try await taskRepository.tasks().contains { $0.projectID == id }
        guard !hasTasks else {
            throw RepositoryError.projectHasTasks(id)
        }
        try await projectRepository.deleteProject(id: id)
    }
}
