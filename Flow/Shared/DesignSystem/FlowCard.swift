import SwiftUI

struct FlowCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                FlowColors.surface,
                in: RoundedRectangle(cornerRadius: FlowRadius.card, style: .continuous)
            )
    }
}
