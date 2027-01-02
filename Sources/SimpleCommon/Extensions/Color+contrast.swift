import SwiftUI

@available(iOS 17.0, macOS 14.0, macCatalyst 17.0, tvOS 17.0, watchOS 10.0, *)
public extension Color {
    /// Black or white, whichever has greater contrast against this color.
    ///
    /// Opacity is composited in non-linear sRGB to match default rendering.
    /// Extended components are retained when calculating linear luminance.
    ///
    /// - Parameters:
    ///   - surface: The opaque color behind this color, used when it is translucent.
    ///   - environment: The current view's environment, used to resolve semantic colors.
    ///
    /// Call from the view's body so tint and appearance changes are reflected.
    func contrastingForeground(over surface: Color, in environment: EnvironmentValues) -> Color {
        ColorContrast(background: self, surface: surface, environment: environment).foreground
    }

    /// An opaque version of this color adjusted to contrast against another color.
    ///
    /// Mixes toward black or white in linear sRGB, choosing the smaller luminance
    /// change that meets the ratio. Colors that already meet it are left unchanged
    /// after compositing. If the ratio is unattainable, returns black or white,
    /// whichever has greater contrast against the reference color.
    ///
    /// Opacity is composited in non-linear sRGB before adjusting contrast in
    /// linear sRGB. Extended components are retained for wide-gamut colors.
    ///
    /// - Parameters:
    ///   - color: The opaque reference color to contrast against.
    ///   - minimumRatio: The desired contrast ratio, defaulting to 3. Values are
    ///     clamped to 1...21; NaN is treated as 1.
    ///   - surface: The opaque color behind this color when it is translucent.
    ///     Defaults to the reference color.
    ///   - environment: The current view's environment, used to resolve semantic colors.
    func contrasting(
        against color: Color,
        minimumRatio: Double = 3,
        over surface: Color? = nil,
        in environment: EnvironmentValues
    ) -> Color {
        let reference = ColorContrast(background: color, surface: color, environment: environment)
        return ColorContrast(background: self, surface: surface ?? color, environment: environment)
            .adjusted(against: reference, minimumRatio: minimumRatio)
    }
}

@available(iOS 17.0, macOS 14.0, macCatalyst 17.0, tvOS 17.0, watchOS 10.0, *)
private struct ColorContrast {
    private let red: Double
    private let green: Double
    private let blue: Double

    init(background: Color, surface: Color, environment: EnvironmentValues) {
        let color = background.resolve(in: environment)
        let surface = surface.resolve(in: environment)
        let composite: Color.Resolved
        if color.opacity == 1 {
            composite = color
        } else if color.opacity == 0 {
            composite = surface
        } else {
            let opacity = color.opacity
            // Match default source-over rendering before measuring luminance.
            composite = Color.Resolved(
                colorSpace: .sRGB,
                red: color.red * opacity + surface.red * (1 - opacity),
                green: color.green * opacity + surface.green * (1 - opacity),
                blue: color.blue * opacity + surface.blue * (1 - opacity)
            )
        }

        // Negative or above-one components can represent valid Display P3 colors.
        red = Double(composite.linearRed)
        green = Double(composite.linearGreen)
        blue = Double(composite.linearBlue)
    }

    private var luminance: Double {
        0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    var foreground: Color {
        let blackContrast = (luminance + 0.05) / 0.05
        let whiteContrast = 1.05 / (luminance + 0.05)
        return blackContrast > whiteContrast ? .black : .white
    }

    private var color: Color {
        Color(.sRGBLinear, red: red, green: green, blue: blue)
    }

    func adjusted(against reference: ColorContrast, minimumRatio: Double) -> Color {
        let ratio = minimumRatio.isNaN ? 1 : min(21, max(1, minimumRatio))
        let referenceLuminance = reference.luminance
        let currentRatio = (max(luminance, referenceLuminance) + 0.05)
            / (min(luminance, referenceLuminance) + 0.05)
        guard currentRatio < ratio else { return color }

        let darkerLuminance = (referenceLuminance + 0.05) / ratio - 0.05
        let lighterLuminance = ratio * (referenceLuminance + 0.05) - 0.05
        let canDarken = darkerLuminance >= 0
        let canLighten = lighterLuminance <= 1

        guard canDarken || canLighten else { return reference.foreground }

        if canDarken && (!canLighten || luminance - darkerLuminance <= lighterLuminance - luminance) {
            let scale = darkerLuminance / luminance
            return Color(.sRGBLinear, red: red * scale, green: green * scale, blue: blue * scale)
        }

        let amount = (lighterLuminance - luminance) / (1 - luminance)
        return Color(
            .sRGBLinear,
            red: red + (1 - red) * amount,
            green: green + (1 - green) * amount,
            blue: blue + (1 - blue) * amount
        )
    }
}
