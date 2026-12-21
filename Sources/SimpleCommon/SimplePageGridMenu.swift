#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import UIKit

/// Standard actions can be combined with any app-specific UIMenu content.
@MainActor public enum SimplePageGridMenu {
    public static func tabVisibility(isVisible: Bool, canHide: Bool = true,
                                     onChange: @escaping (Bool) -> Void) -> UIAction {
        UIAction(title: isVisible ? String(localized: "Remove from Tab Bar", bundle: .module)
                    : String(localized: "Add to Tab Bar", bundle: .module),
                 image: UIImage(systemName: isVisible ? "minus" : "plus"),
                 attributes: isVisible && !canHide ? [.disabled] : []) { _ in onChange(!isVisible) }
    }

    /// Pages grid placement is independent of tab placement and navigation-entry protection.
    public static func gridVisibility(isVisible: Bool, onChange: @escaping (Bool) -> Void) -> UIAction {
        UIAction(title: isVisible ? String(localized: "Remove from Pages Grid", bundle: .module)
                    : String(localized: "Add to Pages Grid", bundle: .module),
                 image: UIImage(systemName: isVisible ? "minus" : "plus")) { _ in onChange(!isVisible) }
    }
}
#endif
