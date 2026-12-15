import SwiftUI

struct AddTaskPlanningFields: View {
    @Binding var dueDate: Date?
    @Binding var estimatedMinutes: String
    @State private var datePickerDraft = Date()
    @State private var isDatePickerExpanded = false

    let calendar: Calendar
    let hasInvalidDuration: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: FlowSpacing.small) {
            HStack(alignment: .top, spacing: FlowSpacing.smallMedium) {
                dueDateField
                durationField
            }

            if isDatePickerExpanded {
                datePicker
            }

            if hasInvalidDuration {
                Text("Enter the duration as a whole number of minutes.")
                    .font(FlowTypography.captionSmall)
                    .foregroundStyle(FlowColors.secondaryText)
            }
        }
    }

    private var dueDateField: some View {
        VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
            fieldLabel("Due date")
            HStack {
                Button {
                    datePickerDraft = dueDate ?? Date()
                    isDatePickerExpanded.toggle()
                } label: {
                    Text(dueDate.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "Add date")
                        .font(FlowTypography.caption)
                        .foregroundStyle(FlowColors.secondaryText)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 2)

                if dueDate != nil {
                    Button {
                        dueDate = nil
                        isDatePickerExpanded = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(FlowColors.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear due date")
                }
            }
            .padding(.horizontal, FlowSpacing.smallMedium)
            .frame(height: 40)
            .background(fieldBackground)
            .accessibilityIdentifier("add-task.due-date")
        }
    }

    private var durationField: some View {
        VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
            fieldLabel("Duration")
            HStack(spacing: FlowSpacing.extraSmall) {
                TextField("Not set", text: $estimatedMinutes)
                    .font(FlowTypography.caption)
                    .keyboardType(.numberPad)
                    .accessibilityLabel("Estimated duration in minutes")
                    .accessibilityIdentifier("add-task.duration")
                if !estimatedMinutes.isEmpty {
                    Text("min")
                        .font(FlowTypography.captionSmall)
                        .foregroundStyle(FlowColors.secondaryText)
                }
            }
            .padding(.horizontal, FlowSpacing.smallMedium)
            .frame(height: 40)
            .background(fieldBackground)
        }
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: FlowRadius.medium, style: .continuous)
            .fill(FlowColors.surface)
            .overlay {
                RoundedRectangle(cornerRadius: FlowRadius.medium, style: .continuous)
                    .stroke(FlowColors.separator, lineWidth: 0.75)
            }
    }

    private var datePicker: some View {
        VStack(alignment: .trailing, spacing: FlowSpacing.small) {
            DatePicker("Due date", selection: $datePickerDraft, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .environment(\.calendar, calendar)
                .environment(\.timeZone, calendar.timeZone)

            Button("Done") {
                dueDate = datePickerDraft
                isDatePickerExpanded = false
            }
            .font(FlowTypography.labelMedium)
        }
        .padding(FlowSpacing.small)
        .background(
            FlowColors.surface,
            in: RoundedRectangle(cornerRadius: FlowRadius.medium, style: .continuous)
        )
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(FlowTypography.captionSmall)
            .foregroundStyle(FlowColors.primaryText)
    }
}
