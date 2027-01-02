import SwiftUI
import XCTest
import SimpleCommon

@available(iOS 17.0, macOS 14.0, macCatalyst 17.0, tvOS 17.0, watchOS 10.0, *)
final class ColorContrastTests: XCTestCase {
    private func environment(_ scheme: ColorScheme = .light) -> EnvironmentValues {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return environment
    }

    func testBlackAndWhiteBackgroundsChooseOppositeForegrounds() {
        for scheme in [ColorScheme.light, .dark] {
            let environment = environment(scheme)
            XCTAssertEqual(Color.black.contrastingForeground(over: .white, in: environment), .white)
            XCTAssertEqual(Color.white.contrastingForeground(over: .black, in: environment), .black)
        }
    }

    func testSemanticBackgroundResolvesInCurrentAppearance() {
        let light = Color.primary.contrastingForeground(over: .white, in: environment(.light))
        let dark = Color.primary.contrastingForeground(over: .black, in: environment(.dark))

        XCTAssertEqual(light, .white)
        XCTAssertEqual(dark, .black)
    }

    func testTransparentBackgroundUsesSurface() {
        let environment = environment()
        let light = Color.clear.contrastingForeground(over: .white, in: environment)
        let dark = Color.clear.contrastingForeground(over: .black, in: environment)

        XCTAssertEqual(light, .black)
        XCTAssertEqual(dark, .white)
        XCTAssertEqual(Color.clear.contrasting(against: .white, over: .black, in: environment).resolve(in: environment).linearRed, 0, accuracy: 0.00001)
    }

    func testTranslucentBackgroundCompositesInLinearColorSpace() {
        let environment = environment()
        let background = Color(.sRGBLinear, red: 0.8, green: 0.4, blue: 0.2, opacity: 0.25)
        let tint = background.contrasting(against: .white, over: .black, in: environment).resolve(in: environment)

        XCTAssertEqual(background.contrastingForeground(over: .black, in: environment), .white)
        XCTAssertEqual(tint.linearRed, 0.2, accuracy: 0.00001)
        XCTAssertEqual(tint.linearGreen, 0.1, accuracy: 0.00001)
        XCTAssertEqual(tint.linearBlue, 0.05, accuracy: 0.00001)
        XCTAssertEqual(tint.opacity, 1)
    }

    func testForegroundChoosesGreaterContrastNearCrossover() {
        let environment = environment()
        for (luminance, foreground) in [(0.17905, Color.white), (0.1792, Color.black)] {
            let background = Color(.sRGBLinear, red: luminance, green: luminance, blue: luminance)
            XCTAssertEqual(background.contrastingForeground(over: .white, in: environment), foreground)
        }
    }

    func testColoredBackgroundsUseRelativeLuminance() {
        let environment = environment()
        let colors: [(Color, Color)] = [
            (Color(.sRGBLinear, red: 1, green: 0, blue: 0), .black),
            (Color(.sRGBLinear, red: 0, green: 1, blue: 0), .black),
            (Color(.sRGBLinear, red: 0, green: 0, blue: 1), .white)
        ]
        for (background, foreground) in colors {
            XCTAssertEqual(background.contrastingForeground(over: .white, in: environment), foreground)
        }
    }

    func testWhiteColorDarkensAgainstWhite() {
        let environment = environment()
        let tint = Color.white.contrasting(against: .white, over: .black, in: environment).resolve(in: environment)

        XCTAssertEqual(tint.linearRed, 0.3, accuracy: 0.00001)
        XCTAssertEqual(tint.linearGreen, 0.3, accuracy: 0.00001)
        XCTAssertEqual(tint.linearBlue, 0.3, accuracy: 0.00001)
        XCTAssertEqual(tint.opacity, 1)
    }

    func testContrastingPreservesDarkColorsAndScalesLightColors() {
        let environment = environment()
        for components in [(0.1, 0.2, 0.3), (0.8, 0.6, 0.2)] {
            let (red, green, blue) = components
            let background = Color(.sRGBLinear, red: red, green: green, blue: blue)
            let tint = background.contrasting(against: .white, over: .white, in: environment).resolve(in: environment)
            let luminance = 0.2126 * Double(tint.linearRed) + 0.7152 * Double(tint.linearGreen) + 0.0722 * Double(tint.linearBlue)

            XCTAssertGreaterThanOrEqual(1.05 / (luminance + 0.05), 3 - 0.00001)
            XCTAssertEqual(Double(tint.linearRed / tint.linearGreen), red / green, accuracy: 0.00001)
            XCTAssertEqual(Double(tint.linearBlue / tint.linearGreen), blue / green, accuracy: 0.00001)
            if red == 0.1 {
                XCTAssertEqual(Double(tint.linearRed), red, accuracy: 0.00001)
                XCTAssertEqual(Double(tint.linearGreen), green, accuracy: 0.00001)
                XCTAssertEqual(Double(tint.linearBlue), blue, accuracy: 0.00001)
            }
        }
    }

    func testCustomRatiosAdjustAgainstBlackAndWhite() {
        let environment = environment()
        for (ratio, dark, light) in [(3.0, 0.3, 0.1), (4.5, 0.18333333, 0.175), (7.0, 0.1, 0.3), (21.0, 0.0, 1.0)] {
            let darker = Color.white.contrasting(against: .white, minimumRatio: ratio, in: environment).resolve(in: environment)
            let lighter = Color.black.contrasting(against: .black, minimumRatio: ratio, in: environment).resolve(in: environment)

            XCTAssertEqual(Double(darker.linearRed), dark, accuracy: 0.00001)
            XCTAssertEqual(Double(darker.linearGreen), dark, accuracy: 0.00001)
            XCTAssertEqual(Double(darker.linearBlue), dark, accuracy: 0.00001)
            XCTAssertEqual(Double(lighter.linearRed), light, accuracy: 0.00001)
            XCTAssertEqual(Double(lighter.linearGreen), light, accuracy: 0.00001)
            XCTAssertEqual(Double(lighter.linearBlue), light, accuracy: 0.00001)
            XCTAssertEqual(darker.opacity, 1)
            XCTAssertEqual(lighter.opacity, 1)
        }
    }

    func testContrastingChoosesSmallerLuminanceChange() {
        let environment = environment()
        let reference = Color(.sRGBLinear, red: 0.15, green: 0.15, blue: 0.15)
        for (value, expected) in [(0.2, 0.01666667), (0.4, 0.55)] {
            let original = Color(.sRGBLinear, red: value, green: value, blue: value)
            let adjusted = original.contrasting(against: reference, in: environment).resolve(in: environment)

            XCTAssertEqual(Double(adjusted.linearRed), expected, accuracy: 0.00001)
            XCTAssertEqual(Double(adjusted.linearGreen), expected, accuracy: 0.00001)
            XCTAssertEqual(Double(adjusted.linearBlue), expected, accuracy: 0.00001)
        }
    }

    func testLighteningMixesColoredReceiverTowardWhite() {
        let environment = environment()
        let original = Color(.sRGBLinear, red: 0.05, green: 0.1, blue: 0.15)
        let adjusted = original.contrasting(against: .black, minimumRatio: 7, in: environment).resolve(in: environment)
        let luminance = 0.2126 * Double(adjusted.linearRed) + 0.7152 * Double(adjusted.linearGreen) + 0.0722 * Double(adjusted.linearBlue)

        XCTAssertEqual(luminance, 0.3, accuracy: 0.00001)
        XCTAssertEqual(Double((1 - adjusted.linearRed) / (1 - adjusted.linearGreen)), 0.95 / 0.9, accuracy: 0.00001)
        XCTAssertEqual(Double((1 - adjusted.linearBlue) / (1 - adjusted.linearGreen)), 0.85 / 0.9, accuracy: 0.00001)
    }

    func testImpossibleRatioReturnsBestAvailableBlackOrWhite() {
        let environment = environment()
        for (value, ratio, expected) in [(0.2, 7.0, Color.black), (0.1, 8.0, Color.white)] {
            let reference = Color(.sRGBLinear, red: value, green: value, blue: value)
            XCTAssertEqual(Color.red.contrasting(against: reference, minimumRatio: ratio, in: environment), expected)
        }
    }

    func testTransparentReceiverDefaultsToReferenceSurface() {
        let environment = environment()
        let adjusted = Color.black.opacity(0.1).contrasting(against: .white, minimumRatio: 1, in: environment).resolve(in: environment)

        XCTAssertEqual(adjusted.linearRed, 0.9, accuracy: 0.00001)
        XCTAssertEqual(adjusted.linearGreen, 0.9, accuracy: 0.00001)
        XCTAssertEqual(adjusted.linearBlue, 0.9, accuracy: 0.00001)
        XCTAssertEqual(adjusted.opacity, 1)
    }

    func testContrastingResolvesSemanticReferenceInCurrentAppearance() {
        let light = environment(.light)
        let dark = environment(.dark)
        let againstBlack = Color.black.contrasting(against: .primary, in: light).resolve(in: light)
        let againstWhite = Color.black.contrasting(against: .primary, in: dark).resolve(in: dark)

        XCTAssertEqual(againstBlack.linearRed, 0.1, accuracy: 0.00001)
        XCTAssertEqual(againstWhite.linearRed, 0, accuracy: 0.00001)
    }

    func testMinimumRatioIsClampedToValidRange() {
        let environment = environment()
        for ratio in [-1.0, 0, 1, .nan, -.infinity] {
            let adjusted = Color.white.contrasting(against: .white, minimumRatio: ratio, in: environment).resolve(in: environment)
            XCTAssertEqual(adjusted.linearRed, 1)
        }
        for ratio in [22.0, .infinity] {
            let adjusted = Color.white.contrasting(against: .white, minimumRatio: ratio, in: environment).resolve(in: environment)
            XCTAssertEqual(adjusted.linearRed, 0, accuracy: 0.00001)
        }
    }
}
