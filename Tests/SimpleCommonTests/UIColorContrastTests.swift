#if canImport(UIKit)
import UIKit
import XCTest
import SimpleCommon

@available(iOS 17.0, macCatalyst 17.0, tvOS 17.0, *)
final class UIColorContrastTests: XCTestCase {
    private func assertGray(
        _ color: UIColor,
        equals gray: CGFloat,
        style: UIUserInterfaceStyle,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        XCTAssertTrue(resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha), file: file, line: line)
        XCTAssertEqual(red, gray, accuracy: 0.00001, file: file, line: line)
        XCTAssertEqual(green, gray, accuracy: 0.00001, file: file, line: line)
        XCTAssertEqual(blue, gray, accuracy: 0.00001, file: file, line: line)
        XCTAssertEqual(alpha, 1, file: file, line: line)
    }

    func testBlackAndWhiteBackgroundsChooseOppositeForegrounds() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            assertGray(UIColor.black.contrastingForeground(over: .white), equals: 1, style: style)
            assertGray(UIColor.white.contrastingForeground(over: .black), equals: 0, style: style)
        }
    }

    func testSemanticBackgroundFollowsAppearance() {
        let foreground = UIColor.label.contrastingForeground(over: .systemBackground)

        assertGray(foreground, equals: 1, style: .light)
        assertGray(foreground, equals: 0, style: .dark)
    }

    func testTransparentBackgroundFollowsSurfaceAppearance() {
        let foreground = UIColor.clear.contrastingForeground(over: .systemBackground)

        assertGray(foreground, equals: 0, style: .light)
        assertGray(foreground, equals: 1, style: .dark)
    }

    func testWhiteColorContrastsAgainstWhite() {
        let tint = UIColor.white.contrasting(against: .white, over: .black)

        // An sRGB component of 0.58383149 has linear luminance 0.3.
        for style in [UIUserInterfaceStyle.light, .dark] {
            assertGray(tint, equals: 0.58383149, style: style)
        }
    }

    func testContrastingFollowsDynamicReceiver() {
        let background = UIColor { traits in
            traits.userInterfaceStyle == .dark ? .white : .black
        }
        let tint = background.contrasting(against: .white, over: .systemBackground)

        assertGray(tint, equals: 0, style: .light)
        assertGray(tint, equals: 0.58383149, style: .dark)
    }

    func testTranslucentColorCompositesOverSurface() {
        let tint = UIColor.white.withAlphaComponent(0.1).contrasting(against: .white, over: .black)

        // Default compositing blends non-linear sRGB components.
        for style in [UIUserInterfaceStyle.light, .dark] {
            assertGray(tint, equals: 0.1, style: style)
        }
    }

    func testCustomMinimumRatioAdjustsAgainstBlackAndWhite() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            assertGray(UIColor.black.contrasting(against: .black, minimumRatio: 7), equals: 0.58383149, style: style)
            assertGray(UIColor.white.contrasting(against: .white, minimumRatio: 7), equals: 0.34919021, style: style)
        }
    }

    func testContrastingFollowsDynamicReference() {
        let reference = UIColor { traits in
            traits.userInterfaceStyle == .dark ? .black : .white
        }
        let adjusted = UIColor.black.contrasting(against: reference)

        assertGray(adjusted, equals: 0, style: .light)
        assertGray(adjusted, equals: 0.34919021, style: .dark)
    }

    func testContrastingFollowsDynamicSurface() {
        let surface = UIColor { traits in
            traits.userInterfaceStyle == .dark ? .black : .white
        }
        let adjusted = UIColor.clear.contrasting(against: .white, over: surface)

        assertGray(adjusted, equals: 0.58383149, style: .light)
        assertGray(adjusted, equals: 0, style: .dark)
    }

    func testTranslucentColorsChooseWhiteAndPreserveVisibleGray() {
        let background = UIColor.black.withAlphaComponent(0.6)
        for style in [UIUserInterfaceStyle.light, .dark] {
            assertGray(background.contrastingForeground(over: .white), equals: 1, style: style)
            assertGray(background.contrasting(against: .white), equals: 0.4, style: style)
        }
    }

    func testDisplayP3ReferenceMeetsMinimumRatio() throws {
        let reference = UIColor(displayP3Red: 0.85, green: 0, blue: 0, alpha: 1)
        let adjusted = UIColor.black.contrasting(against: reference, minimumRatio: 4.5)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.extendedLinearSRGB))
        for style in [UIUserInterfaceStyle.light, .dark] {
            assertGray(reference.contrastingForeground(over: .white), equals: 1, style: style)
            let traits = UITraitCollection(userInterfaceStyle: style)
            func luminance(_ color: UIColor) throws -> CGFloat {
                let converted = try XCTUnwrap(color.resolvedColor(with: traits).cgColor.converted(to: space, intent: .relativeColorimetric, options: nil))
                let components = try XCTUnwrap(converted.components)
                return 0.2126 * components[0] + 0.7152 * components[1] + 0.0722 * components[2]
            }
            let ratio = try (luminance(adjusted) + 0.05) / (luminance(reference) + 0.05)
            XCTAssertGreaterThanOrEqual(ratio, 4.5 - 0.00001)
        }
    }
}
#endif
