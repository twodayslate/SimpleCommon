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

    func testTranslucentBackgroundCompositesInNonLinearColorSpace() {
        let environment = environment()
        let background = Color(.sRGB, red: 0.8, green: 0.4, blue: 0.2, opacity: 0.25)
        let tint = background.contrasting(against: .white, over: .black, in: environment).resolve(in: environment)

        XCTAssertEqual(background.contrastingForeground(over: .black, in: environment), .white)
        XCTAssertEqual(tint.red, 0.2, accuracy: 0.00001)
        XCTAssertEqual(tint.green, 0.1, accuracy: 0.00001)
        XCTAssertEqual(tint.blue, 0.05, accuracy: 0.00001)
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

        XCTAssertEqual(adjusted.red, 0.9, accuracy: 0.00001)
        XCTAssertEqual(adjusted.green, 0.9, accuracy: 0.00001)
        XCTAssertEqual(adjusted.blue, 0.9, accuracy: 0.00001)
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

    @MainActor
    private func renderedColor(_ background: Color, over surface: Color) throws -> Color.Resolved {
        let renderer = ImageRenderer(content: background.background(surface).frame(width: 8, height: 8))
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(
                data: bytes.baseAddress, width: 1, height: 1,
                bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return Color.Resolved(
            colorSpace: .sRGB,
            red: Float(pixel[0]) / 255,
            green: Float(pixel[1]) / 255,
            blue: Float(pixel[2]) / 255
        )
    }

    @MainActor
    func testTranslucentForegroundMatchesRenderedBackground() throws {
        let environment = environment()
        for (background, surface) in [(Color.black.opacity(0.6), Color.white), (.white.opacity(0.4), .black)] {
            let rendered = try renderedColor(background, over: surface)
            let luminance = 0.2126 * Double(rendered.linearRed) + 0.7152 * Double(rendered.linearGreen) + 0.0722 * Double(rendered.linearBlue)

            XCTAssertEqual(rendered.red, 0.4, accuracy: 1.0 / 255)
            XCTAssertGreaterThan(1.05 / (luminance + 0.05), 4.5)
            XCTAssertEqual(background.contrastingForeground(over: surface, in: environment), .white)
        }
    }

    @MainActor
    func testSufficientlyContrastingTranslucentColorPreservesRenderedAppearance() throws {
        let environment = environment()
        let cases: [(Color, Color)] = [
            (.black.opacity(0.6), .white),
            (.white.opacity(0.4), .black),
            (Color(.sRGB, red: 0.8, green: 0.4, blue: 0.2, opacity: 0.25), .black)
        ]
        for (background, surface) in cases {
            let rendered = try renderedColor(background, over: surface)
            let adjusted = background.contrasting(against: .white, over: surface, in: environment).resolve(in: environment)

            XCTAssertEqual(adjusted.red, rendered.red, accuracy: 1.0 / 255)
            XCTAssertEqual(adjusted.green, rendered.green, accuracy: 1.0 / 255)
            XCTAssertEqual(adjusted.blue, rendered.blue, accuracy: 1.0 / 255)
        }
    }

    func testDisplayP3ReferenceUsesExtendedLuminanceForContrast() {
        let environment = environment()
        let reference = Color(.displayP3, red: 0.85, green: 0, blue: 0)
        let resolved = reference.resolve(in: environment)
        let referenceLuminance = 0.2126 * Double(resolved.linearRed) + 0.7152 * Double(resolved.linearGreen) + 0.0722 * Double(resolved.linearBlue)
        let adjusted = Color.black.contrasting(against: reference, minimumRatio: 4.5, in: environment).resolve(in: environment)
        let adjustedLuminance = 0.2126 * Double(adjusted.linearRed) + 0.7152 * Double(adjusted.linearGreen) + 0.0722 * Double(adjusted.linearBlue)

        XCTAssertLessThan(resolved.linearGreen, 0)
        XCTAssertEqual(reference.contrastingForeground(over: .white, in: environment), .white)
        XCTAssertGreaterThanOrEqual((adjustedLuminance + 0.05) / (referenceLuminance + 0.05), 4.5 - 0.00001)
    }

    func testSufficientlyContrastingDisplayP3ColorPreservesExtendedComponents() {
        let environment = environment()
        let original = Color(.displayP3, red: 0.85, green: 0, blue: 0)
        let before = original.resolve(in: environment)
        let after = original.contrasting(against: .white, in: environment).resolve(in: environment)

        XCTAssertEqual(after.linearRed, before.linearRed, accuracy: 0.00001)
        XCTAssertEqual(after.linearGreen, before.linearGreen, accuracy: 0.00001)
        XCTAssertEqual(after.linearBlue, before.linearBlue, accuracy: 0.00001)
    }

    func testDarkenedDisplayP3ColorPreservesExtendedComponents() {
        let environment = environment()
        let original = Color(.displayP3, red: 0.85, green: 0, blue: 0)
        let adjusted = original.contrasting(against: .white, minimumRatio: 7, in: environment).resolve(in: environment)
        let luminance = 0.2126 * Double(adjusted.linearRed) + 0.7152 * Double(adjusted.linearGreen) + 0.0722 * Double(adjusted.linearBlue)

        XCTAssertLessThan(adjusted.linearGreen, 0)
        XCTAssertLessThan(adjusted.linearBlue, 0)
        XCTAssertEqual(luminance, 0.1, accuracy: 0.00001)
    }
}
