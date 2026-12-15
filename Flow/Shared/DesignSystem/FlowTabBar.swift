import SwiftUI

enum FlowTab: String, CaseIterable, Identifiable {
    case today
    case inbox
    case plan
    case projects
    case ai

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .inbox: "Inbox"
        case .plan: "Plan"
        case .projects: "Projects"
        case .ai: "AI"
        }
    }

    var imageName: String {
        switch self {
        case .today: "Today"
        case .inbox: "Inbox"
        case .plan: "Plan"
        case .projects: "Projects"
        case .ai: "AI"
        }
    }

    var preservesOriginalColors: Bool {
        self == .inbox || self == .ai
    }
}

struct FlowTabBar: View {
    @Binding var selection: FlowTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(FlowTab.allCases) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 2) {
                        icon(for: tab)
                            .frame(width: 24, height: 24)

                        Text(tab.title)
                            .font(.system(size: 10, weight: selection == tab ? .semibold : .regular))
                            .foregroundStyle(selection == tab ? FlowColors.sage : FlowColors.secondaryText)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background {
                        if selection == tab {
                            RoundedRectangle(cornerRadius: FlowRadius.selectedTab, style: .continuous)
                                .fill(FlowColors.sageSubtle.opacity(0.72))
                                .overlay {
                                    RoundedRectangle(cornerRadius: FlowRadius.selectedTab, style: .continuous)
                                        .stroke(.white.opacity(0.48), lineWidth: 1)
                                }
                                .padding(.horizontal, 4)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityValue(selection == tab ? "Selected" : "")
            }
        }
        .padding(.vertical, 6)
        .frame(height: 70)
        .glassEffect(
            .regular,
            in: RoundedRectangle(cornerRadius: FlowRadius.tabBar, style: .continuous)
        )
    }

    @ViewBuilder
    private func icon(for tab: FlowTab) -> some View {
        if tab.preservesOriginalColors {
            Image(tab.imageName)
                .resizable()
                .scaledToFit()
        } else {
            Image(tab.imageName)
                .resizable()
                .renderingMode(.template)
                .scaledToFit()
                .foregroundStyle(selection == tab ? FlowColors.sage : FlowColors.secondaryText)
        }
    }
}
