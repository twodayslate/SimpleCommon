# SimpleCommon

SwiftUI utilties and views that just feel native

Reusable [Pages and reorderable cards](Documentation/Pages.md) include a page layout
model, UIKit grid, SwiftUI wrapper, shared `SimplePageGridButton` styling, customizable
cards, settings controls, and Duo-aware geometry.

One app-owned layout supplies independent tab and Pages grid placement, automatic
grid reorder commits, shared settings/menu controls, and selection fallback helpers.

## Color contrast

`Color` and `UIColor` extensions choose readable colors for user-selected tints,
including black, white, semantic colors, and translucent colors. Available on iOS 17,
macOS 14, Mac Catalyst 17, and tvOS 17 or later.

```swift
@Environment(\.self) private var environment

// Resolve in the view's body so appearance and tint changes are reflected.
Text("Preview")
    .foregroundStyle(selectedTint.contrastingForeground(over: surfaceColor, in: environment))
    .padding()
    .background(selectedTint)
    .background(surfaceColor)

Toggle("Enabled", isOn: $isEnabled)
    .tint(selectedTint.contrasting(against: .white, over: surfaceColor, in: environment))
```

Pass the opaque color behind the tint as `surfaceColor` (for example,
`Color(uiColor: .secondarySystemGroupedBackground)` in an iOS settings form).
`contrastingForeground` chooses black or white for the greater contrast ratio.
`contrasting(against:)` adjusts the selected color to meet a contrast ratio of 3:1
by default. Set `minimumRatio: 4.5` or another value when needed. It mixes toward
black or white in linear sRGB, choosing the smaller luminance change. Colors that
already meet the ratio are unchanged after compositing. If the requested ratio
is unattainable, it returns whichever of black or white has greater contrast.

The reference color passed to `against:` must be opaque. A translucent receiver
is composited over the optional `over:` surface, which defaults to the reference
color. Opacity is composited in non-linear sRGB to match default rendering, before
calculating linear luminance. Extended sRGB components are preserved for Display P3
and other wide-gamut colors. The result is opaque. Ratios are clamped to 1...21;
NaN is treated as 1.

The `UIColor` methods return dynamic colors that resolve the tint and surface
using the current traits when displayed:

```swift
label.textColor = selectedTint.contrastingForeground(over: surfaceColor)
toggle.onTintColor = selectedTint.contrasting(against: .white, over: surfaceColor)
label.textColor = selectedTint.contrasting(against: surfaceColor, minimumRatio: 4.5)
```
