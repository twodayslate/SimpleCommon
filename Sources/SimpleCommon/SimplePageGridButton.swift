import SwiftUI

/// A page launcher button with shared card content, plain button styling, and a
/// rectangular tap target spanning the label's full width. The enclosing
/// ``SimplePageGrid`` supplies the background, corner radius, and editing interaction.
///
/// Use a title and symbol for a standard card, or supply custom icon, title, and
/// supplementary views. Standard SwiftUI modifiers control tint, disabled state,
/// context menus, and accessibility.
public struct SimplePageGridButton<Label: View>: View {
    private let action: () -> Void
    private let label: Label

    /// Creates a page button with a custom label and the shared interaction styling.
    public init(action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.action = action
        self.label = label()
    }

    public var body: some View {
        #if canImport(UIKit) && !os(tvOS) && !os(watchOS)
        if #available(iOS 16.0, macCatalyst 16.0, *) {
            button.pageGridReorderActions()
        } else {
            button
        }
        #else
        button
        #endif
    }

    private var button: some View {
        Button(action: action) {
            label
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension SimplePageGridButton {
    /// Creates a standard card with custom icon, title, and supplementary content.
    public init<Icon: View, Title: View, Supplement: View>(
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder title: () -> Title,
        @ViewBuilder supplement: () -> Supplement
    ) where Label == SimplePageCard<Icon, Title, Supplement> {
        self.init(action: action) {
            SimplePageCard(icon: icon, title: title, supplement: supplement)
        }
    }

    /// Creates a standard card with a custom icon and title.
    public init<Icon: View, Title: View>(
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder title: () -> Title
    ) where Label == SimplePageCard<Icon, Title, EmptyView> {
        self.init(action: action, icon: icon, title: title, supplement: { EmptyView() })
    }
}

extension SimplePageGridButton where Label == SimplePageCard<Image, Text, EmptyView> {
    /// Creates a standard card from a localized title key and an SF Symbol.
    /// The title is resolved in the consuming app's localization bundle.
    public init(_ titleKey: LocalizedStringKey, systemImage: String, action: @escaping () -> Void) {
        self.init(action: action) {
            SimplePageCard(titleKey, systemImage: systemImage)
        }
    }

    /// Creates a standard card from a runtime title and an SF Symbol.
    /// As with Button, runtime strings are displayed verbatim.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage: String, action: @escaping () -> Void) {
        self.init(title: Text(title), image: Image(systemName: systemImage), action: action)
    }

    /// Creates a standard card with caller-configured text and an image, including
    /// asset images and Text values with explicit localization bundles or tables.
    public init(title: Text, image: Image, action: @escaping () -> Void) {
        self.init(action: action) {
            SimplePageCard(title: title, image: image)
        }
    }
}
