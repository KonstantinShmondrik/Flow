import SwiftUI

enum FlowSpacing {
    static let extraSmall: CGFloat = 4
    static let small: CGFloat = 8
    static let smallMedium: CGFloat = 12
    static let medium: CGFloat = 16
    static let mediumLarge: CGFloat = 20
    static let large: CGFloat = 24
    static let extraLarge: CGFloat = 32

    static let pageInset = large
}

enum FlowRadius {
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let card: CGFloat = 22
    static let selectedTab: CGFloat = 18
    static let tabBar: CGFloat = 28
    static let pill: CGFloat = 999
}

enum FlowTypography {
    static let displayLarge = Font.system(size: 32, weight: .semibold)
    static let heading1 = Font.system(size: 28, weight: .semibold)
    static let heading2 = Font.system(size: 22, weight: .semibold)
    static let heading3 = Font.system(size: 17, weight: .semibold)
    static let body = Font.system(size: 17, weight: .regular)
    static let bodySecondary = Font.system(size: 15, weight: .regular)
    static let labelMedium = Font.system(size: 15, weight: .medium)
    static let caption = Font.system(size: 13, weight: .regular)
    static let captionSmall = Font.system(size: 11, weight: .medium)

    static let screenTitle = displayLarge
    static let sectionTitle = heading2
}

enum FlowColors {
    static let background = color(hex: 0xF7F5EF)
    static let surface = color(hex: 0xFFFEFC)
    static let primaryText = color(hex: 0x343630)
    static let secondaryText = color(hex: 0x77766F)
    static let sage = color(hex: 0x667D63)
    static let sageSubtle = color(hex: 0xE7EDE3)
    static let rose = color(hex: 0xF2E2E3)
    static let roseText = color(hex: 0x91666B)
    static let sand = color(hex: 0xEFE6D7)
    static let sandText = color(hex: 0x826D4F)
    static let separator = color(hex: 0xDEDCD4)

    static let accent = sage

    private static func color(hex: UInt32) -> Color {
        Color(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
