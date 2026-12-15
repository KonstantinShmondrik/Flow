import Foundation
import Testing
@testable import Flow

@Test func taskOperationsCreateRetrieveUpdateCompleteReopenAndDelete() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let operations = TaskOperations(repository: repository)
    let project = Project(name: "Health")
    try await repository.save(project)
    let dueDate = try CalendarDate(year: 2026, month: 11, day: 29)
    let preferredTime = PreferredTime(date: dueDate, period: .morning)

    let task = try await operations.createTask(
        title: "Call the dentist",
        projectID: project.id,
        planningDate: dueDate,
        dueDate: dueDate,
        preferredTime: preferredTime,
        priority: .high,
        estimatedDuration: .seconds(1_800),
        notes: "Ask about the follow-up",
        schedulingPolicy: .fixed
    )

    #expect(task.title == "Call the dentist")
    #expect(task.planningDate == dueDate)
    #expect(task.schedulingPolicy == .fixed)
    #expect(try await operations.task(for: task.id) == task)
    #expect(try await operations.tasks() == [task])

    let interval = try ScheduledInterval(
        start: Date(timeIntervalSince1970: 1_000),
        end: Date(timeIntervalSince1970: 2_000)
    )
    let timeBlock = try await TimeBlockOperations(repository: repository).createTimeBlock(
        taskID: task.id,
        interval: interval
    )

    var updatedTask = task
    updatedTask.title = "Call the new dentist"
    try await operations.updateTask(updatedTask)
    #expect(try await operations.task(for: task.id)?.title == "Call the new dentist")

    try await operations.setCompletion(of: task.id, to: true)
    #expect(try await operations.task(for: task.id)?.isCompleted == true)
    #expect(try await repository.timeBlocks(for: task.id) == [timeBlock])
    try await operations.setCompletion(of: task.id, to: false)
    #expect(try await operations.task(for: task.id)?.isCompleted == false)

    try await operations.deleteTask(id: task.id)
    #expect(try await operations.task(for: task.id) == nil)
    do {
        try await TimeBlockOperations(repository: repository).deleteTimeBlock(id: timeBlock.id)
        Issue.record("Expected deleting the Task to remove its TimeBlocks")
    } catch let error as RepositoryError {
        #expect(error == .timeBlockNotFound(timeBlock.id))
    }
}

@Test func taskOperationsPropagateMissingEntityErrors() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let operations = TaskOperations(repository: repository)
    let missingTask = Task(id: TaskID(), title: "Missing")

    do {
        try await operations.updateTask(missingTask)
        Issue.record("Expected update of a missing Task to fail")
    } catch let error as RepositoryError {
        #expect(error == .taskNotFound(missingTask.id))
    }

    do {
        try await operations.setCompletion(of: missingTask.id, to: true)
        Issue.record("Expected completion of a missing Task to fail")
    } catch let error as RepositoryError {
        #expect(error == .taskNotFound(missingTask.id))
    }
}

@Test func taskOperationsPropagateRepositoryFailures() async throws {
    let failure = RepositoryError.persistenceFailure
    let operations = TaskOperations(repository: FailingTaskRepository(failure: failure))

    do {
        _ = try await operations.tasks()
        Issue.record("Expected repository failure to propagate")
    } catch let error as RepositoryError {
        #expect(error == failure)
    }
}

@Test func projectOperationsCreateRetrieveUpdateAndRefuseDeletionWhileReferenced() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let operations = ProjectOperations(projectRepository: repository, taskRepository: repository)
    let project = try await operations.createProject(name: "Health")

    #expect(try await operations.project(for: project.id) == project)
    #expect(try await operations.projects() == [project])

    var renamedProject = project
    renamedProject.name = "Personal health"
    try await operations.updateProject(renamedProject)
    #expect(try await operations.project(for: project.id)?.name == "Personal health")

    let task = try await TaskOperations(repository: repository).createTask(
        title: "Call the dentist",
        projectID: project.id
    )
    do {
        try await operations.deleteProject(id: project.id)
        Issue.record("Expected Project deletion to be refused while Tasks reference it")
    } catch let error as RepositoryError {
        #expect(error == .projectHasTasks(project.id))
    }
    #expect(try await operations.project(for: project.id) != nil)

    try await TaskOperations(repository: repository).deleteTask(id: task.id)
    try await operations.deleteProject(id: project.id)
    #expect(try await operations.project(for: project.id) == nil)
}

@Test func projectOperationsReportMissingProjectOnUpdate() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let operations = ProjectOperations(projectRepository: repository, taskRepository: repository)
    let project = Project(name: "Missing")

    do {
        try await operations.updateProject(project)
        Issue.record("Expected update of a missing Project to fail")
    } catch let error as RepositoryError {
        #expect(error == .projectNotFound(project.id))
    }
}

@Test func timeBlockOperationsCreateRetrieveUpdateAndDelete() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let operations = TimeBlockOperations(repository: repository)
    let task = try await TaskOperations(repository: repository).createTask(title: "Call the dentist")
    let firstInterval = try ScheduledInterval(
        start: Date(timeIntervalSince1970: 1_000),
        end: Date(timeIntervalSince1970: 2_000)
    )
    let timeBlock = try await operations.createTimeBlock(taskID: task.id, interval: firstInterval)
    #expect(try await operations.timeBlocks(for: task.id) == [timeBlock])

    let movedInterval = try ScheduledInterval(
        start: Date(timeIntervalSince1970: 3_000),
        end: Date(timeIntervalSince1970: 4_000)
    )
    var movedTimeBlock = timeBlock
    movedTimeBlock.interval = movedInterval
    try await operations.updateTimeBlock(movedTimeBlock)
    let storedBlocks = try await operations.timeBlocks(for: task.id)
    #expect(storedBlocks == [movedTimeBlock])
    #expect(storedBlocks.first?.taskID == task.id)
    #expect(storedBlocks.first?.interval == movedInterval)

    try await operations.deleteTimeBlock(id: timeBlock.id)
    #expect(try await operations.timeBlocks(for: task.id).isEmpty)
}

@Test func schedulingPolicyDoesNotPreventManualTimeBlockChanges() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let taskOperations = TaskOperations(repository: repository)
    let timeBlockOperations = TimeBlockOperations(repository: repository)
    let dueDate = try CalendarDate(year: 2026, month: 11, day: 30)
    let taskWithDueDate = try await taskOperations.createTask(
        title: "Prepare the appointment",
        dueDate: dueDate
    )

    #expect(taskWithDueDate.schedulingPolicy == .flexible)
    #expect(try await timeBlockOperations.timeBlocks(for: taskWithDueDate.id).isEmpty)

    let fixedTask = try await taskOperations.createTask(
        title: "Dentist appointment",
        schedulingPolicy: .fixed
    )
    let originalInterval = try ScheduledInterval(
        start: Date(timeIntervalSince1970: 1_000),
        end: Date(timeIntervalSince1970: 2_000)
    )
    let timeBlock = try await timeBlockOperations.createTimeBlock(
        taskID: fixedTask.id,
        interval: originalInterval
    )
    let movedInterval = try ScheduledInterval(
        start: Date(timeIntervalSince1970: 3_000),
        end: Date(timeIntervalSince1970: 4_000)
    )
    var movedTimeBlock = timeBlock
    movedTimeBlock.interval = movedInterval

    try await timeBlockOperations.updateTimeBlock(movedTimeBlock)

    #expect(try await taskOperations.task(for: fixedTask.id)?.schedulingPolicy == .fixed)
    #expect(try await timeBlockOperations.timeBlocks(for: fixedTask.id) == [movedTimeBlock])
    #expect(try await timeBlockOperations.timeBlocks(for: fixedTask.id).first?.interval == movedInterval)
}

@Test func timeBlockUpdateDoesNotCreateOrReassignBlocks() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let repository = SwiftDataLocalRepositories(modelContainer: container)
    let operations = TimeBlockOperations(repository: repository)
    let firstTask = try await TaskOperations(repository: repository).createTask(title: "First")
    let secondTask = try await TaskOperations(repository: repository).createTask(title: "Second")
    let interval = try ScheduledInterval(
        start: Date(timeIntervalSince1970: 1_000),
        end: Date(timeIntervalSince1970: 2_000)
    )
    let timeBlock = try await operations.createTimeBlock(taskID: firstTask.id, interval: interval)
    let reassignedBlock = TimeBlock(id: timeBlock.id, taskID: secondTask.id, interval: interval)

    do {
        try await operations.updateTimeBlock(reassignedBlock)
        Issue.record("Expected update to preserve the original Task relationship")
    } catch let error as RepositoryError {
        #expect(error == .timeBlockNotFound(timeBlock.id))
    }

    let nonexistentBlock = TimeBlock(taskID: firstTask.id, interval: interval)
    do {
        try await operations.updateTimeBlock(nonexistentBlock)
        Issue.record("Expected update of a missing TimeBlock to fail")
    } catch let error as RepositoryError {
        #expect(error == .timeBlockNotFound(nonexistentBlock.id))
    }

    #expect(try await operations.timeBlocks(for: firstTask.id) == [timeBlock])
    #expect(try await operations.timeBlocks(for: secondTask.id).isEmpty)
}

private actor FailingTaskRepository: TaskRepository {
    private let failure: RepositoryError

    init(failure: RepositoryError) {
        self.failure = failure
    }

    func task(for id: TaskID) async throws -> Task? { throw failure }
    func tasks() async throws -> [Task] { throw failure }
    func save(_ task: Task) async throws { throw failure }
    func deleteTask(id: TaskID) async throws { throw failure }
    func timeBlocks(for taskID: TaskID) async throws -> [TimeBlock] { throw failure }
    func save(_ timeBlock: TimeBlock) async throws { throw failure }
    func deleteTimeBlock(id: TimeBlockID) async throws { throw failure }
    func planningData() async throws -> PlanningRepositoryData { throw failure }
    func applyScheduleChanges(_ batch: ScheduleChangeBatch) async throws { throw failure }
}
