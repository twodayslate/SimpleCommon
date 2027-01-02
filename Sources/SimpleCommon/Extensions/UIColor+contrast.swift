#if canImport(UIKit)
import SwiftUI
import UIKit

@available(iOS 17.0, macCatalyst 17.0, tvOS 17.0, *)
public extension UIColor {
    /// A dynamic black or white foreground with greater contrast against this color.
    ///
    /// Both colors are resolved using the traits where the result is displayed.
    /// Opacity uses non-linear sRGB compositing; extended color components are retained.
    /// - Parameter surface: The opaque color behind this color, used when it is translucent.
    func contrastingForeground(over surface: UIColor) -> UIColor {
        UIColor { traits in
            let background = Color(uiColor: self.resolvedColor(with: traits))
            let surface = Color(uiColor: surface.resolvedColor(with: traits))
            return UIColor(background.contrastingForeground(over: surface, in: EnvironmentValues()))
        }
    }

    /// A dynamic opaque version of this color adjusted to contrast against another color.
    ///
    /// Mixes toward black or white in linear sRGB, choosing the smaller luminance
    /// change that meets the ratio. If it is unattainable, returns black or white,
    /// whichever has greater contrast. Colors resolve using the display's traits.
    /// Opacity uses non-linear sRGB compositing; extended color components are retained.
    ///
    /// - Parameters:
    ///   - color: The opaque reference color to contrast against.
    ///   - minimumRatio: The desired contrast ratio, defaulting to 3. Values are
    ///     clamped to 1...21; NaN is treated as 1.
    ///   - surface: The opaque color behind this color when it is translucent.
    ///     Defaults to the reference color.
    func contrasting(
        against color: UIColor,
        minimumRatio: Double = 3,
        over surface: UIColor? = nil
    ) -> UIColor {
        UIColor { traits in
            let background = Color(uiColor: self.resolvedColor(with: traits))
            let reference = Color(uiColor: color.resolvedColor(with: traits))
            let surface = surface.map { Color(uiColor: $0.resolvedColor(with: traits)) }
            return UIColor(background.contrasting(
                against: reference,
                minimumRatio: minimumRatio,
                over: surface,
                in: EnvironmentValues()
            ))
        }
    }
}
#endif
