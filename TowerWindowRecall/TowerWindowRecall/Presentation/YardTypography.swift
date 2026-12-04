import SwiftUI

extension Font {
    static func yardDisplay(_ style: TextStyle) -> Font {
        .custom("BarlowCondensed-Bold", size: yardPointSize(style), relativeTo: style)
    }

    static func yardBody(_ style: TextStyle) -> Font {
        .custom(style == .headline ? "Barlow-SemiBold" : "Barlow-Regular",
                size: yardPointSize(style), relativeTo: style)
    }

    private static func yardPointSize(_ style: TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 36
        case .title: 30
        case .title2: 25
        case .title3: 22
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 14
        case .caption: 13
        case .caption2: 12
        default: 17
        }
    }
}
