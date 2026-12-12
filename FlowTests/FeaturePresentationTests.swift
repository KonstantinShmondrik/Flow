import Foundation
import Testing
@testable import Flow

@MainActor
@Test func todayViewModelLoadsPersistedTasksAndRefreshesCompletion() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let dependencies = FlowDependencies(modelContainer: container)
    let calendar = LocalPlanningDate.calendar()
    let date = try #require(LocalPlanningDate.today(in: calendar))
    let task = try await dependencies.taskOperations.createTask(title: "Finish review", dueDate: date)
    let model = TodayViewModel(dependencies: dependencies)

    await model.load()
    #expect(model.dailyPlan?.unscheduledTasks.map(\.id) == [task.id])

    await model.toggleCompletion(for: task)

    #expect(model.dailyPlan?.completedTasks.map(\.id) == [task.id])
    #expect(model.errorMessage == nil)
}

@MainActor
@Test func planViewModelRejectsWithoutWritingAndRefreshesAfterAcceptance() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let dependencies = FlowDependencies(modelContainer: container)
    let date = try CalendarDate(year: 2026, month: 11, day: 29)
    let task = try await dependencies.taskOperations.createTask(
        title: "Prepare report",
        dueDate: date,
        estimatedDuration: .seconds(1_800)
    )
    let model = PlanViewModel(dependencies: dependencies, initialDate: date)

    await model.load()
    await model.generateProposal()
    #expect(model.proposalReview?.proposal.newTimeBlocks.count == 1)
    #expect(try await dependencies.timeBlockOperations.timeBlocks(for: task.id).isEmpty)

    model.rejectProposal()
    #expect(model.proposalReview == nil)
    #expect(try await dependencies.timeBlockOperations.timeBlocks(for: task.id).isEmpty)

    await model.generateProposal()
    await model.acceptProposal()

    #expect(model.proposalReview == nil)
    #expect(model.dailyPlan?.scheduledTasks.map(\.task.id) == [task.id])
    #expect(try await dependencies.timeBlockOperations.timeBlocks(for: task.id).count == 1)
    #expect(model.errorMessage == nil)
}
