import Foundation
import Testing
@testable import Flow

@Test func flowDependenciesComposeApplicationOperationsOverSharedPersistence() async throws {
    let container = try FlowPersistence.makeContainer(isStoredInMemoryOnly: true)
    let dependencies = FlowDependencies(modelContainer: container)
    let date = try CalendarDate(year: 2026, month: 11, day: 29)

    let project = try await dependencies.projectOperations.createProject(name: "Health")
    let task = try await dependencies.taskOperations.createTask(
        title: "Call the dentist",
        projectID: project.id,
        dueDate: date
    )
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
    let start = try #require(calendar.date(from: DateComponents(
        year: date.year,
        month: date.month,
        day: date.day,
        hour: 10
    )))
    let end = try #require(calendar.date(byAdding: .hour, value: 1, to: start))
    let interval = try ScheduledInterval(
        start: start,
        end: end
    )
    let timeBlock = try await dependencies.timeBlockOperations.createTimeBlock(
        taskID: task.id,
        interval: interval
    )
    let plan = try await dependencies.dailyPlanOperations.dailyPlan(for: date, calendar: calendar)
    let planningRequest = PlanningRequest(
        planningPeriod: interval,
        availableIntervals: [interval],
        calendar: calendar
    )
    let proposal = try await dependencies.planningOperations.generateProposal(for: planningRequest)

    #expect(try await dependencies.projectOperations.project(for: project.id) == project)
    #expect(plan.scheduledTasks.map(\.task.id) == [task.id])
    #expect(plan.scheduledTasks.first?.timeBlocks.map(\.timeBlock.id) == [timeBlock.id])
    #expect(plan.scheduledTasks.first?.timeBlocks.first?.visibleInterval == interval)
    #expect(proposal.proposal.retainedTimeBlocks.contains(where: { $0.id == timeBlock.id }))
    #expect(proposal.proposal.newTimeBlocks.isEmpty)
}
