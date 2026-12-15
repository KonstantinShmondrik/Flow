import Foundation
import SwiftData
import Testing
@testable import Flow

@MainActor
@Test func taskSchedulingPolicyPersistsAndRestoresBothValues() throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let context = ModelContext(container)
    let flexibleTask = Task(title: "Flexible task")
    let fixedTask = Task(title: "Fixed commitment", schedulingPolicy: .fixed)

    context.insert(try TaskPersistenceModel(task: flexibleTask))
    context.insert(try TaskPersistenceModel(task: fixedTask))
    try context.save()

    let readContext = ModelContext(container)
    let restoredTasks = try readContext.fetch(FetchDescriptor<TaskPersistenceModel>())
    let restoredPolicies = try Dictionary(
        uniqueKeysWithValues: restoredTasks.map { model in
            let task = try model.toDomain()
            return (task.id, task.schedulingPolicy)
        }
    )

    #expect(restoredPolicies[flexibleTask.id] == .flexible)
    #expect(restoredPolicies[fixedTask.id] == .fixed)
}

@MainActor
@Test func persistenceRoundTripsPhaseTwoDomainDataAndRelationships() throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let context = ModelContext(container)
    let project = Project(name: "Health")
    let projectModel = ProjectPersistenceModel(project: project)
    let dueDate = try CalendarDate(year: 2026, month: 11, day: 22)
    let preferredDate = try CalendarDate(year: 2026, month: 11, day: 23)
    let planningDate = try CalendarDate(year: 2026, month: 11, day: 24)
    let task = Task(
        title: "Call the dentist",
        projectID: project.id,
        planningDate: planningDate,
        dueDate: dueDate,
        preferredTime: PreferredTime(date: preferredDate, period: .morning),
        priority: .high,
        estimatedDuration: .seconds(1_800),
        notes: "Ask about the follow-up",
        isCompleted: true,
        schedulingPolicy: .fixed
    )
    let taskModel = try TaskPersistenceModel(task: task, project: projectModel)
    let interval = try ScheduledInterval(
        start: Date(timeIntervalSince1970: 1_000),
        end: Date(timeIntervalSince1970: 2_800)
    )
    let timeBlock = TimeBlock(taskID: task.id, interval: interval)
    let timeBlockModel = try TimeBlockPersistenceModel(timeBlock: timeBlock, task: taskModel)

    context.insert(projectModel)
    context.insert(taskModel)
    context.insert(timeBlockModel)
    try context.save()

    let readContext = ModelContext(container)
    let restoredProjectModel = try #require(readContext.fetch(FetchDescriptor<ProjectPersistenceModel>()).first)
    let restoredTaskModel = try #require(readContext.fetch(FetchDescriptor<TaskPersistenceModel>()).first)
    let restoredTimeBlockModel = try #require(readContext.fetch(FetchDescriptor<TimeBlockPersistenceModel>()).first)
    let restoredTask = try restoredTaskModel.toDomain()
    let restoredTimeBlock = try restoredTimeBlockModel.toDomain()

    #expect(restoredProjectModel.domainValue == project)
    #expect(restoredTask == task)
    #expect(restoredTask.projectID == project.id)
    #expect(restoredTask.planningDate == planningDate)
    #expect(restoredTask.dueDate == dueDate)
    #expect(restoredTask.preferredTime == task.preferredTime)
    #expect(restoredTask.priority == .high)
    #expect(restoredTask.estimatedDuration == .seconds(1_800))
    #expect(restoredTask.notes == task.notes)
    #expect(restoredTask.isCompleted)
    #expect(restoredTask.schedulingPolicy == .fixed)
    #expect(restoredTimeBlock == timeBlock)
    #expect(restoredTaskModel.timeBlocks.count == 1)
    #expect(restoredProjectModel.tasks.count == 1)
}

@MainActor
@Test func migratesLegacyPersistentStoreWithoutChangingExistingData() throws {
    let storeDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("Flow-Legacy-Store-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: storeDirectory) }
    let storeURL = storeDirectory.appendingPathComponent("Flow.store")

    let expected = try PrePlanningDateSchema.createStore(at: storeURL)

    do {
        let container = try FlowPersistence.makeContainer(at: storeURL)
        let context = ModelContext(container)
        let projects = try context.fetch(FetchDescriptor<ProjectPersistenceModel>())
        let tasks = try context.fetch(FetchDescriptor<TaskPersistenceModel>())
        let timeBlocks = try context.fetch(FetchDescriptor<TimeBlockPersistenceModel>())
        let projectModel = try #require(projects.first)
        let taskModel = try #require(tasks.first)
        let timeBlockModel = try #require(timeBlocks.first)
        let task = try taskModel.toDomain()
        let timeBlock = try timeBlockModel.toDomain()

        #expect(projects.count == 1)
        #expect(tasks.count == 1)
        #expect(timeBlocks.count == 1)
        #expect(projectModel.id == expected.project.id.rawValue)
        #expect(projectModel.name == expected.project.name)
        #expect(projectModel.tasks.map(\.id) == [expected.task.id.rawValue])
        #expect(task.id == expected.task.id)
        #expect(task.title == expected.task.title)
        #expect(task.projectID == expected.task.projectID)
        #expect(task.planningDate == nil)
        #expect(task.dueDate == expected.task.dueDate)
        #expect(task.preferredTime == expected.task.preferredTime)
        #expect(task.priority == expected.task.priority)
        #expect(task.estimatedDuration == expected.task.estimatedDuration)
        #expect(task.notes == expected.task.notes)
        #expect(task.isCompleted == expected.task.isCompleted)
        #expect(task.schedulingPolicy == expected.task.schedulingPolicy)
        #expect(taskModel.timeBlocks.count == 1)
        #expect(timeBlock.id == expected.timeBlock.id)
        #expect(timeBlock.taskID == expected.timeBlock.taskID)
        #expect(timeBlock.interval == expected.timeBlock.interval)
    }
}

@MainActor
@Test func deletingTaskCascadesToItsTimeBlocks() throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let context = ModelContext(container)
    let task = Task(title: "Call the dentist")
    let taskModel = try TaskPersistenceModel(task: task)
    let timeBlock = TimeBlock(
        taskID: task.id,
        interval: try ScheduledInterval(
            start: Date(timeIntervalSince1970: 1_000),
            end: Date(timeIntervalSince1970: 2_800)
        )
    )
    let timeBlockModel = try TimeBlockPersistenceModel(timeBlock: timeBlock, task: taskModel)

    context.insert(taskModel)
    context.insert(timeBlockModel)
    try context.save()
    context.delete(taskModel)
    try context.save()

    #expect(try context.fetch(FetchDescriptor<TimeBlockPersistenceModel>()).isEmpty)
}

private enum PrePlanningDateSchema: VersionedSchema {
    // These model declarations mirror FlowPersistence.swift at cecb87a, before the three planningDate columns existed.
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [ProjectPersistenceModel.self, TaskPersistenceModel.self, TimeBlockPersistenceModel.self]
    }

    @Model
    final class ProjectPersistenceModel {
        var id: UUID
        var name: String

        @Relationship(deleteRule: .deny, inverse: \TaskPersistenceModel.project)
        var tasks: [TaskPersistenceModel] = []

        init(id: UUID, name: String) {
            self.id = id
            self.name = name
        }
    }

    @Model
    final class TaskPersistenceModel {
        var id: UUID
        var title: String
        var dueDateYear: Int?
        var dueDateMonth: Int?
        var dueDateDay: Int?
        var preferredDateYear: Int?
        var preferredDateMonth: Int?
        var preferredDateDay: Int?
        var preferredTimePeriod: String?
        var priority: String?
        var estimatedDurationSeconds: Int64?
        var estimatedDurationAttoseconds: Int64?
        var notes: String?
        var isCompleted: Bool
        var schedulingPolicy: String

        var project: ProjectPersistenceModel?

        @Relationship(deleteRule: .cascade, inverse: \TimeBlockPersistenceModel.task)
        var timeBlocks: [TimeBlockPersistenceModel] = []

        init(task: Task, project: ProjectPersistenceModel?) {
            id = task.id.rawValue
            title = task.title
            dueDateYear = task.dueDate?.year
            dueDateMonth = task.dueDate?.month
            dueDateDay = task.dueDate?.day
            preferredDateYear = task.preferredTime?.date?.year
            preferredDateMonth = task.preferredTime?.date?.month
            preferredDateDay = task.preferredTime?.date?.day
            preferredTimePeriod = task.preferredTime.map(Self.encode)
            priority = task.priority.map(Self.encode)
            if let estimatedDuration = task.estimatedDuration {
                let components = estimatedDuration.components
                estimatedDurationSeconds = components.seconds
                estimatedDurationAttoseconds = components.attoseconds
            } else {
                estimatedDurationSeconds = nil
                estimatedDurationAttoseconds = nil
            }
            notes = task.notes
            isCompleted = task.isCompleted
            schedulingPolicy = Self.encode(task.schedulingPolicy)
            self.project = project
        }

        private static func encode(_ policy: SchedulingPolicy) -> String {
            switch policy {
            case .flexible: "flexible"
            case .fixed: "fixed"
            }
        }

        private static func encode(_ priority: TaskPriority) -> String {
            switch priority {
            case .low: "low"
            case .normal: "normal"
            case .high: "high"
            }
        }

        private static func encode(_ preferredTime: PreferredTime) -> String {
            switch preferredTime.period {
            case .anytime: "anytime"
            case .morning: "morning"
            case .afternoon: "afternoon"
            case .evening: "evening"
            }
        }
    }

    @Model
    final class TimeBlockPersistenceModel {
        var id: UUID
        var start: Date
        var end: Date
        var task: TaskPersistenceModel

        init(timeBlock: TimeBlock, task: TaskPersistenceModel) {
            id = timeBlock.id.rawValue
            start = timeBlock.interval.start
            end = timeBlock.interval.end
            self.task = task
        }
    }

    struct ExpectedData {
        let project: Project
        let task: Task
        let timeBlock: TimeBlock
    }

    static func createStore(at storeURL: URL) throws -> ExpectedData {
        let schema = Schema(versionedSchema: Self.self)
        let configuration = ModelConfiguration(schema: schema, url: storeURL)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)

        let project = Project(name: "Legacy project")
        let dueDate = try CalendarDate(year: 2026, month: 12, day: 20)
        let preferredDate = try CalendarDate(year: 2026, month: 12, day: 18)
        let task = Task(
            title: "Legacy task",
            projectID: project.id,
            dueDate: dueDate,
            preferredTime: PreferredTime(date: preferredDate, period: .afternoon),
            priority: .high,
            estimatedDuration: .seconds(5_400),
            notes: "Preserve these notes",
            schedulingPolicy: .fixed
        )
        let projectModel = ProjectPersistenceModel(id: project.id.rawValue, name: project.name)
        let taskModel = TaskPersistenceModel(task: task, project: projectModel)
        let interval = try ScheduledInterval(
            start: Date(timeIntervalSince1970: 1_798_000_000),
            end: Date(timeIntervalSince1970: 1_798_005_400)
        )
        let timeBlock = TimeBlock(taskID: task.id, interval: interval)
        let timeBlockModel = TimeBlockPersistenceModel(timeBlock: timeBlock, task: taskModel)
        projectModel.tasks = [taskModel]
        taskModel.timeBlocks = [timeBlockModel]

        context.insert(projectModel)
        context.insert(taskModel)
        context.insert(timeBlockModel)
        try context.save()

        return ExpectedData(
            project: project,
            task: task,
            timeBlock: timeBlock
        )
    }
}
