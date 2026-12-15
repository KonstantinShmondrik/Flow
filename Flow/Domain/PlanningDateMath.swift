import Foundation

enum PlanningDateMath {
    static func meetsDeadline(_ interval: ScheduledInterval, dueDate: CalendarDate?, calendar: Calendar) -> Bool {
        guard let dueDate else { return true }
        let components = calendar.dateComponents([.year, .month, .day], from: interval.end)
        guard let year = components.year, let month = components.month, let day = components.day else {
            return false
        }
        return (year, month, day) <= (dueDate.year, dueDate.month, dueDate.day)
    }

    static func dateBoundary(_ date: CalendarDate, calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: date.year, month: date.month, day: date.day))
    }

    static func dayInterval(for date: CalendarDate, calendar: Calendar) -> ScheduledInterval? {
        guard let boundary = dateBoundary(date, calendar: calendar),
              let day = calendar.dateInterval(of: .day, for: boundary)
        else {
            return nil
        }
        return try? ScheduledInterval(start: day.start, end: day.end)
    }

    static func crossesPeriodBoundary(_ interval: ScheduledInterval, period: ScheduledInterval) -> Bool {
        interval.start < period.start && interval.end > period.start
            || interval.start < period.end && interval.end > period.end
    }

    static func intersection(_ lhs: ScheduledInterval, _ rhs: ScheduledInterval) -> ScheduledInterval? {
        let start = max(lhs.start, rhs.start)
        let end = min(lhs.end, rhs.end)
        guard start < end else { return nil }
        return try? ScheduledInterval(start: start, end: end)
    }

    static func timeInterval(for duration: Duration) -> TimeInterval? {
        let components = duration.components
        let value = Double(components.seconds) + Double(components.attoseconds) / 1_000_000_000_000_000_000
        return value.isFinite ? value : nil
    }
}
