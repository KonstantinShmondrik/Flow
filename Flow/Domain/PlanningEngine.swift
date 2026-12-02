import Foundation

struct PlanningEngine: Sendable {
    func plan(_ input: PlanningInput) throws -> PlanProposal {
        guard input.calendar.identifier == .gregorian else {
            throw PlanningError.calendarMustBeGregorian
        }

        let taskByID = try makeTaskIndex(input.tasks)
        try validateTimeBlocks(input.timeBlocks, taskByID: taskByID)
        let originalConflicts = conflicts(in: input.timeBlocks, during: input.planningPeriod)
        let periodWindows = mergedAvailableIntervals(input.availableIntervals, within: input.planningPeriod)
        let blocksByTask = Dictionary(grouping: input.timeBlocks, by: \.taskID)
        let prepared = makeInitialState(
            input: input,
            taskByID: taskByID,
            blocksByTask: blocksByTask,
            availableWindows: periodWindows
        )
        var state = prepared.state

        let flexibleTasks = input.tasks
            .filter {
                !$0.isCompleted && $0.schedulingPolicy == .flexible
                    && !prepared.boundaryTaskIDs.contains($0.id)
            }
            .sorted(by: taskPrecedes)

        for task in flexibleTasks {
            let existingBlocks = (blocksByTask[task.id] ?? [])
                .filter { PlanningDateMath.intersection($0.interval, input.planningPeriod) != nil }
                .sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }
            process(
                task,
                existingBlocks: existingBlocks,
                input: input,
                state: &state
            )
        }

        return PlanProposal(
            retainedTimeBlocks: state.retainedBlocks.sorted(by: blockPrecedes),
            preservedTimeBlocksOutsidePlanningPeriod: state.preservedOutsideBlocks.sorted(by: blockPrecedes),
            movedTimeBlocks: state.movedBlocks.sorted {
                $0.id.rawValue.uuidString < $1.id.rawValue.uuidString
            },
            replacedTimeBlocks: state.replacedBlocks.sorted { $0.rawValue.uuidString < $1.rawValue.uuidString },
            newTimeBlocks: state.newBlocks.sorted { taskIDPrecedes($0.taskID, $1.taskID) },
            originalConflicts: originalConflicts,
            remainingConflicts: resultingConflicts(
                retained: state.retainedBlocks,
                moved: state.movedBlocks,
                replaced: state.replacedBlocks,
                new: state.newBlocks,
                period: input.planningPeriod
            ),
            unscheduledTasks: state.unscheduledTasks
        )
    }
}

private enum PlacementResult {
    case placed(ScheduledInterval)
    case unavailable(UnscheduledReason)
}

private struct PlanningState {
    var freeIntervals: [ScheduledInterval]
    var retainedBlocks: [TimeBlock]
    var preservedOutsideBlocks: [TimeBlock] = []
    var movedBlocks: [MovedTimeBlock] = []
    var replacedBlocks: [TimeBlockID] = []
    var newBlocks: [ProposedTimeBlock] = []
    var unscheduledTasks: [UnscheduledTask] = []
}

private extension PlanningEngine {
    func makeInitialState(
        input: PlanningInput,
        taskByID: [TaskID: Task],
        blocksByTask: [TaskID: [TimeBlock]],
        availableWindows: [ScheduledInterval]
    ) -> (state: PlanningState, boundaryTaskIDs: Set<TaskID>) {
        let boundaryTaskIDs = Set(input.timeBlocks.compactMap { block in
            PlanningDateMath.crossesPeriodBoundary(block.interval, period: input.planningPeriod)
                ? block.taskID : nil
        })
        let outsideBlocks = input.timeBlocks.filter { block in
            PlanningDateMath.intersection(block.interval, input.planningPeriod) == nil
        }
        let preservedBlocks = input.timeBlocks.filter { block in
            guard let task = taskByID[block.taskID] else { return false }
            return (task.isCompleted || task.schedulingPolicy == .fixed || boundaryTaskIDs.contains(block.taskID))
                && PlanningDateMath.intersection(block.interval, input.planningPeriod) != nil
        }
        var state = PlanningState(
            freeIntervals: subtract(
                preservedBlocks.map(\.interval), from: availableWindows, within: input.planningPeriod
            ),
            retainedBlocks: preservedBlocks,
            preservedOutsideBlocks: outsideBlocks
        )

        for task in input.tasks
            .filter({
                boundaryTaskIDs.contains($0.id) && !$0.isCompleted && $0.schedulingPolicy == .flexible
                    && (blocksByTask[$0.id]?.count ?? 0) > 1
            })
            .sorted(by: taskPrecedes) {
            state.unscheduledTasks.append(.init(
                taskID: task.id,
                reason: .existingBlockCrossesPlanningPeriod
            ))
        }

        return (state, boundaryTaskIDs)
    }

    func process(
        _ task: Task,
        existingBlocks: [TimeBlock],
        input: PlanningInput,
        state: inout PlanningState
    ) {
        if existingBlocks.count == 1, let existing = existingBlocks.first,
           isSuitable(existing.interval, task: task, freeIntervals: state.freeIntervals, calendar: input.calendar) {
            state.retainedBlocks.append(existing)
            state.freeIntervals = subtract(
                [existing.interval], from: state.freeIntervals, within: input.planningPeriod
            )
            return
        }

        guard let duration = task.estimatedDuration else {
            preserve(
                existingBlocks,
                for: task,
                reason: .missingEstimatedDuration,
                state: &state,
                period: input.planningPeriod
            )
            return
        }

        guard duration > .zero else {
            preserve(
                existingBlocks,
                for: task,
                reason: .invalidEstimatedDuration,
                state: &state,
                period: input.planningPeriod
            )
            return
        }

        switch findPlacement(for: task, duration: duration, in: state.freeIntervals, calendar: input.calendar) {
        case let .placed(interval):
            addPlacement(interval, for: task, replacing: existingBlocks, state: &state, period: input.planningPeriod)
        case let .unavailable(reason):
            preserve(
                existingBlocks,
                for: task,
                reason: reason,
                state: &state,
                period: input.planningPeriod
            )
        }
    }

    func addPlacement(
        _ interval: ScheduledInterval,
        for task: Task,
        replacing oldBlocks: [TimeBlock],
        state: inout PlanningState,
        period: ScheduledInterval
    ) {
        if oldBlocks.count == 1, let existing = oldBlocks.first {
            state.movedBlocks.append(.init(
                id: existing.id,
                taskID: task.id,
                originalInterval: existing.interval,
                proposedInterval: interval
            ))
        } else {
            state.replacedBlocks.append(contentsOf: oldBlocks.map(\.id))
            state.newBlocks.append(.init(taskID: task.id, interval: interval))
        }
        state.freeIntervals = subtract([interval], from: state.freeIntervals, within: period)
    }

    func preserve(
        _ blocks: [TimeBlock],
        for task: Task,
        reason: UnscheduledReason,
        state: inout PlanningState,
        period: ScheduledInterval
    ) {
        state.retainedBlocks.append(contentsOf: blocks)
        state.freeIntervals = subtract(blocks.map(\.interval), from: state.freeIntervals, within: period)
        state.unscheduledTasks.append(.init(taskID: task.id, reason: reason))
    }

    func makeTaskIndex(_ tasks: [Task]) throws -> [TaskID: Task] {
        var index: [TaskID: Task] = [:]
        for task in tasks {
            guard index[task.id] == nil else {
                throw PlanningError.duplicateTaskID(task.id)
            }
            index[task.id] = task
        }
        return index
    }

    func validateTimeBlocks(_ blocks: [TimeBlock], taskByID: [TaskID: Task]) throws {
        var seenIDs: Set<TimeBlockID> = []
        for block in blocks {
            guard seenIDs.insert(block.id).inserted else {
                throw PlanningError.duplicateTimeBlockID(block.id)
            }
            guard taskByID[block.taskID] != nil else {
                throw PlanningError.missingTaskForTimeBlock(block.taskID)
            }
        }
    }

    func mergedAvailableIntervals(
        _ intervals: [ScheduledInterval],
        within period: ScheduledInterval
    ) -> [ScheduledInterval] {
        let clipped = intervals.compactMap { PlanningDateMath.intersection($0, period) }
            .sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        var merged: [ScheduledInterval] = []

        for interval in clipped {
            guard let last = merged.popLast() else {
                merged.append(interval)
                continue
            }

            if interval.start <= last.end,
               let joined = try? ScheduledInterval(start: last.start, end: max(last.end, interval.end)) {
                merged.append(joined)
            } else {
                merged.append(last)
                merged.append(interval)
            }
        }

        return merged
    }

    func subtract(
        _ occupiedIntervals: [ScheduledInterval],
        from windows: [ScheduledInterval],
        within period: ScheduledInterval
    ) -> [ScheduledInterval] {
        occupiedIntervals.reduce(windows) { remaining, occupied in
            guard let clipped = PlanningDateMath.intersection(occupied, period) else { return remaining }
            return remaining.flatMap { window in
                guard let overlap = PlanningDateMath.intersection(window, clipped) else { return [window] }
                var pieces: [ScheduledInterval] = []
                if window.start < overlap.start,
                   let left = try? ScheduledInterval(start: window.start, end: overlap.start) {
                    pieces.append(left)
                }
                if overlap.end < window.end,
                   let right = try? ScheduledInterval(start: overlap.end, end: window.end) {
                    pieces.append(right)
                }
                return pieces
            }
        }
    }

    func isSuitable(
        _ interval: ScheduledInterval,
        task: Task,
        freeIntervals: [ScheduledInterval],
        calendar: Calendar
    ) -> Bool {
        freeIntervals.contains { $0.start <= interval.start && interval.end <= $0.end }
            && PlanningDateMath.meetsDeadline(interval, dueDate: task.dueDate, calendar: calendar)
    }

    func findPlacement(
        for task: Task,
        duration: Duration,
        in freeIntervals: [ScheduledInterval],
        calendar: Calendar
    ) -> PlacementResult {
        guard let seconds = PlanningDateMath.timeInterval(for: duration), seconds > 0 else {
            return .unavailable(.invalidEstimatedDuration)
        }

        let earliestCandidates = freeIntervals.compactMap { window -> ScheduledInterval? in
            let end = window.start.addingTimeInterval(seconds)
            guard end <= window.end else { return nil }
            return try? ScheduledInterval(start: window.start, end: end)
        }

        let preferredCandidate: ScheduledInterval? = {
            guard let preferredDate = task.preferredTime?.date,
                  let dayStart = PlanningDateMath.dateBoundary(preferredDate, calendar: calendar),
                  let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)
            else { return nil }

            return freeIntervals.compactMap { window -> ScheduledInterval? in
                let start = max(window.start, dayStart)
                guard start < dayEnd else { return nil }
                let end = start.addingTimeInterval(seconds)
                guard end <= window.end,
                      let interval = try? ScheduledInterval(start: start, end: end),
                      PlanningDateMath.meetsDeadline(interval, dueDate: task.dueDate, calendar: calendar)
                else { return nil }
                return interval
            }.min { $0.start < $1.start }
        }()

        if let preferredCandidate {
            return .placed(preferredCandidate)
        }

        let deadlineCandidates = earliestCandidates.filter {
            PlanningDateMath.meetsDeadline($0, dueDate: task.dueDate, calendar: calendar)
        }
        if let earliest = deadlineCandidates.min(by: { $0.start < $1.start }) {
            return .placed(earliest)
        }

        return .unavailable(earliestCandidates.isEmpty ? .insufficientAvailableTime : .deadlineCannotBeMet)
    }

    func conflicts(in blocks: [TimeBlock], during period: ScheduledInterval) -> [PlanningConflict] {
        var found: [PlanningConflict] = []
        for firstIndex in blocks.indices {
            for secondIndex in blocks.indices where secondIndex > firstIndex {
                let first = blocks[firstIndex]
                let second = blocks[secondIndex]
                guard let overlap = PlanningDateMath.intersection(first.interval, second.interval),
                      let scopedOverlap = PlanningDateMath.intersection(overlap, period)
                else { continue }
                found.append(conflict(.existing(first.id), .existing(second.id), overlap: scopedOverlap))
            }
        }
        return found.sorted(by: conflictPrecedes)
    }

    func resultingConflicts(
        retained: [TimeBlock],
        moved: [MovedTimeBlock],
        replaced: [TimeBlockID],
        new: [ProposedTimeBlock],
        period: ScheduledInterval
    ) -> [PlanningConflict] {
        let replacedSet = Set(replaced)
        var resulting: [(PlanningBlockReference, ScheduledInterval)] = retained
            .filter { !replacedSet.contains($0.id) }
            .map { (.existing($0.id), $0.interval) }
        resulting.append(contentsOf: moved.map { (.existing($0.id), $0.proposedInterval) })
        resulting.append(contentsOf: new.map { (.proposed($0.taskID), $0.interval) })
        resulting.sort { blockReferencePrecedes($0.0, $1.0) }

        var found: [PlanningConflict] = []
        for firstIndex in resulting.indices {
            for secondIndex in resulting.indices where secondIndex > firstIndex {
                let (firstRef, firstInterval) = resulting[firstIndex]
                let (secondRef, secondInterval) = resulting[secondIndex]
                guard let overlap = PlanningDateMath.intersection(firstInterval, secondInterval),
                      let scopedOverlap = PlanningDateMath.intersection(overlap, period)
                else { continue }
                found.append(conflict(firstRef, secondRef, overlap: scopedOverlap))
            }
        }
        return found.sorted(by: conflictPrecedes)
    }

    func conflict(
        _ lhs: PlanningBlockReference,
        _ rhs: PlanningBlockReference,
        overlap: ScheduledInterval
    ) -> PlanningConflict {
        if blockReferencePrecedes(rhs, lhs) {
            return PlanningConflict(firstBlock: rhs, secondBlock: lhs, overlap: overlap)
        }
        return PlanningConflict(firstBlock: lhs, secondBlock: rhs, overlap: overlap)
    }

    func taskPrecedes(_ lhs: Task, _ rhs: Task) -> Bool {
        let leftPriority = priorityRank(lhs.priority)
        let rightPriority = priorityRank(rhs.priority)
        if leftPriority != rightPriority { return leftPriority < rightPriority }

        switch (lhs.dueDate, rhs.dueDate) {
        case let (left?, right?) where left != right:
            return (left.year, left.month, left.day) < (right.year, right.month, right.day)
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        default:
            return taskIDPrecedes(lhs.id, rhs.id)
        }
    }

    func priorityRank(_ priority: TaskPriority?) -> Int {
        switch priority {
        case .high: 0
        case .normal: 1
        case .low: 2
        case nil: 3
        }
    }

    func taskIDPrecedes(_ lhs: TaskID, _ rhs: TaskID) -> Bool {
        lhs.rawValue.uuidString < rhs.rawValue.uuidString
    }

    func blockPrecedes(_ lhs: TimeBlock, _ rhs: TimeBlock) -> Bool {
        lhs.id.rawValue.uuidString < rhs.id.rawValue.uuidString
    }

    func blockReferencePrecedes(_ lhs: PlanningBlockReference, _ rhs: PlanningBlockReference) -> Bool {
        switch (lhs, rhs) {
        case let (.existing(left), .existing(right)):
            return left.rawValue.uuidString < right.rawValue.uuidString
        case (.existing, .proposed):
            return true
        case (.proposed, .existing):
            return false
        case let (.proposed(left), .proposed(right)):
            return taskIDPrecedes(left, right)
        }
    }

    func conflictPrecedes(_ lhs: PlanningConflict, _ rhs: PlanningConflict) -> Bool {
        if lhs.overlap.start != rhs.overlap.start { return lhs.overlap.start < rhs.overlap.start }
        if lhs.overlap.end != rhs.overlap.end { return lhs.overlap.end < rhs.overlap.end }
        if lhs.firstBlock != rhs.firstBlock { return blockReferencePrecedes(lhs.firstBlock, rhs.firstBlock) }
        return blockReferencePrecedes(lhs.secondBlock, rhs.secondBlock)
    }
}
