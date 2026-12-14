import SwiftUI

struct AddTaskSheet: View {
    @Bindable var model: TodayViewModel

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var selectedProjectID: ProjectID?
    @State private var dueDate: Date?
    @State private var estimatedMinutes = ""

    private let calendar = LocalPlanningDate.calendar()

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: FlowSpacing.medium) {
                    header
                    titleField

                    Text("You can add details now or later")
                        .font(FlowTypography.caption)
                        .foregroundStyle(FlowColors.secondaryText)

                    projectField
                    AddTaskPlanningFields(
                        dueDate: $dueDate,
                        estimatedMinutes: $estimatedMinutes,
                        calendar: calendar,
                        hasInvalidDuration: hasInvalidDuration
                    )

                    if let taskCreationErrorMessage = model.taskCreationErrorMessage {
                        Text(taskCreationErrorMessage)
                            .font(FlowTypography.caption)
                            .foregroundStyle(FlowColors.secondaryText)
                            .accessibilityIdentifier("add-task.error")
                    }
                }
                .padding(.horizontal, FlowSpacing.pageInset)
                .padding(.top, FlowSpacing.small)
                .padding(.bottom, FlowSpacing.medium)
            }

            saveButton
        }
        .background(FlowColors.background)
        .presentationDetents([.fraction(0.58), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(FlowColors.background)
        .task { await model.loadProjects() }
        .tint(FlowColors.sage)
        .accessibilityIdentifier("add-task.sheet")
    }

    private var saveButton: some View {
        Button {
            _Concurrency.Task {
                let created = await model.createTask(
                    title: title,
                    projectID: selectedProjectID,
                    dueDate: dueDate.flatMap { LocalPlanningDate.makeCalendarDate(from: $0, calendar: calendar) },
                    estimatedDuration: estimatedDuration
                )
                if created { dismiss() }
            }
        } label: {
            HStack {
                Spacer()
                if model.isSavingTask {
                    ProgressView().tint(.white)
                } else {
                    Text("Save")
                        .font(FlowTypography.labelMedium)
                }
                Spacer()
            }
            .foregroundStyle(.white)
            .frame(height: 52)
            .background(FlowColors.sage, in: RoundedRectangle(cornerRadius: FlowRadius.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(model.isSavingTask || hasInvalidDuration)
        .padding(.horizontal, FlowSpacing.pageInset)
        .padding(.top, FlowSpacing.small)
        .padding(.bottom, FlowSpacing.medium)
        .background(FlowColors.background)
    }

    private var header: some View {
        HStack {
            Text("New task")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(FlowColors.primaryText)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(FlowColors.secondaryText)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel")
        }
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
            fieldLabel("Task name")
            TextField("What do you need to do?", text: $title)
                .font(FlowTypography.bodySecondary)
                .padding(.horizontal, FlowSpacing.medium)
                .frame(height: 44)
                .background {
                    RoundedRectangle(cornerRadius: FlowRadius.medium, style: .continuous)
                        .fill(FlowColors.surface)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: FlowRadius.medium, style: .continuous)
                        .stroke(FlowColors.separator, lineWidth: 0.75)
                }
                .accessibilityIdentifier("add-task.title")
        }
    }

    private var projectField: some View {
        VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
            fieldLabel("Project")
            Menu {
                Button("No project") { selectedProjectID = nil }
                ForEach(model.projects, id: \.id) { project in
                    Button(project.name) { selectedProjectID = project.id }
                }
            } label: {
                HStack {
                    Text(selectedProject?.name ?? (model.isLoadingProjects ? "Loading…" : "No project"))
                        .font(FlowTypography.bodySecondary)
                        .foregroundStyle(FlowColors.secondaryText)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(FlowColors.secondaryText)
                }
                .padding(.horizontal, FlowSpacing.medium)
                .frame(height: 44)
                .background {
                    RoundedRectangle(cornerRadius: FlowRadius.medium, style: .continuous)
                        .fill(FlowColors.surface)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: FlowRadius.medium, style: .continuous)
                        .stroke(FlowColors.separator, lineWidth: 0.75)
                }
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Project, \(selectedProject?.name ?? "No project")")

            if let projectErrorMessage = model.projectErrorMessage {
                HStack(spacing: FlowSpacing.extraSmall) {
                    Text(projectErrorMessage)
                        .font(FlowTypography.captionSmall)
                        .foregroundStyle(FlowColors.secondaryText)
                    Button("Retry") { _Concurrency.Task { await model.loadProjects() } }
                        .font(FlowTypography.captionSmall)
                }
            }
        }
    }

    private var selectedProject: Project? {
        model.projects.first { $0.id == selectedProjectID }
    }

    private var estimatedDuration: Duration? {
        guard !estimatedMinutes.isEmpty, let minutes = Int64(estimatedMinutes) else { return nil }
        let seconds = minutes.multipliedReportingOverflow(by: 60)
        guard !seconds.overflow else { return nil }
        return .seconds(seconds.partialValue)
    }

    private var hasInvalidDuration: Bool {
        !estimatedMinutes.isEmpty && estimatedDuration == nil
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(FlowTypography.captionSmall)
            .foregroundStyle(FlowColors.primaryText)
    }
}
