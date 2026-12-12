import SwiftUI

@main
struct FlowApp: App {
    @State private var startupState: StartupState

    init() {
        do {
            _startupState = State(initialValue: .ready(try FlowDependencies()))
        } catch {
            _startupState = State(initialValue: .failed(error.localizedDescription))
        }
    }

    var body: some Scene {
        WindowGroup {
            switch startupState {
            case let .ready(dependencies):
                RootTabView(dependencies: dependencies)
            case let .failed(message):
                StartupFailureView(message: message)
            }
        }
    }
}

private enum StartupState {
    case ready(FlowDependencies)
    case failed(String)
}

private struct RootTabView: View {
    @State private var selection: AppTab = .today
    @State private var todayModel: TodayViewModel
    @State private var planModel: PlanViewModel

    init(dependencies: FlowDependencies) {
        _todayModel = State(initialValue: TodayViewModel(dependencies: dependencies))
        _planModel = State(initialValue: PlanViewModel(dependencies: dependencies))
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab("Today", systemImage: "sun.max", value: .today) {
                TodayView(model: todayModel)
            }

            Tab("Inbox", systemImage: "tray", value: .inbox) {
                PlaceholderDestinationView(title: "Inbox")
            }

            Tab("Plan", systemImage: "calendar", value: .plan) {
                PlanView(model: planModel)
            }

            Tab("Projects", systemImage: "folder", value: .projects) {
                PlaceholderDestinationView(title: "Projects")
            }

            Tab("AI", systemImage: "sparkles", value: .ai) {
                PlaceholderDestinationView(title: "AI")
            }

            Tab("Settings", systemImage: "gearshape", value: .settings) {
                PlaceholderDestinationView(title: "Settings")
            }
        }
        .tint(FlowColors.accent)
        .background(FlowColors.background.ignoresSafeArea())
        .task(id: selection) {
            switch selection {
            case .today:
                await todayModel.load()
            case .plan:
                await planModel.load()
            case .inbox, .projects, .ai, .settings:
                break
            }
        }
    }
}

private enum AppTab: Hashable {
    case today
    case inbox
    case plan
    case projects
    case ai
    case settings
}

private struct PlaceholderDestinationView: View {
    let title: String

    var body: some View {
        VStack(spacing: FlowSpacing.small) {
            Text(title)
                .font(FlowTypography.screenTitle)
                .foregroundStyle(FlowColors.primaryText)
                .accessibilityAddTraits(.isHeader)

            Text("Coming soon")
                .font(FlowTypography.body)
                .foregroundStyle(FlowColors.secondaryText)
        }
        .padding(FlowSpacing.pageInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct StartupFailureView: View {
    let message: String

    var body: some View {
        VStack(spacing: FlowSpacing.small) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .accessibilityHidden(true)

            Text("Flow could not start")
                .font(FlowTypography.screenTitle)
                .accessibilityAddTraits(.isHeader)

            Text("Local data could not be initialized.")
                .font(FlowTypography.body)

            Text(message)
                .font(.footnote)
                .textSelection(.enabled)
        }
        .foregroundStyle(FlowColors.primaryText)
        .padding(FlowSpacing.pageInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FlowColors.background.ignoresSafeArea())
    }
}
