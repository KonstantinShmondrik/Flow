import SwiftUI

struct FlowTaskRow: View {
    let task: Task
    let detail: String?
    let onToggleCompletion: () -> Void

    var body: some View {
        Button(action: onToggleCompletion) {
            HStack(alignment: .top, spacing: FlowSpacing.medium) {
                completionIcon
                    .frame(width: 22, height: 22)
                    .padding(.top, FlowSpacing.extraSmall)

                VStack(alignment: .leading, spacing: FlowSpacing.extraSmall) {
                    Text(task.title)
                        .font(.system(size: 16, weight: .regular))
                        .strikethrough(task.isCompleted)
                        .foregroundStyle(task.isCompleted ? FlowColors.secondaryText : FlowColors.primaryText)

                    if let detail {
                        Text(detail)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(FlowColors.secondaryText)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 58, alignment: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            task.isCompleted ? "Mark \(task.title) incomplete" : "Mark \(task.title) complete"
        )
    }

    @ViewBuilder
    private var completionIcon: some View {
        if task.isCompleted {
            Image(systemName: "checkmark.circle")
                .foregroundStyle(FlowColors.sage)
                .accessibilityHidden(true)
        } else {
            Image("CompletionControl")
                .renderingMode(.template)
                .foregroundStyle(FlowColors.secondaryText)
                .accessibilityHidden(true)
        }
    }
}
