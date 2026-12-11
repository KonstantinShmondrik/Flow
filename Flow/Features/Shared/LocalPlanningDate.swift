import Foundation

enum LocalPlanningDate {
    static func calendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func today(in calendar: Calendar) -> CalendarDate? {
        makeCalendarDate(from: Date(), calendar: calendar)
    }

    static func addingDays(_ count: Int, to date: CalendarDate, calendar: Calendar) -> CalendarDate? {
        guard let boundary = PlanningDateMath.dateBoundary(date, calendar: calendar),
              let shifted = calendar.date(byAdding: .day, value: count, to: boundary)
        else {
            return nil
        }
        return makeCalendarDate(from: shifted, calendar: calendar)
    }

    static func date(for calendarDate: CalendarDate, calendar: Calendar) -> Date? {
        PlanningDateMath.dateBoundary(calendarDate, calendar: calendar)
    }

    private static func makeCalendarDate(from date: Date, calendar: Calendar) -> CalendarDate? {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year, let month = components.month, let day = components.day else {
            return nil
        }
        return try? CalendarDate(year: year, month: month, day: day)
    }
}
