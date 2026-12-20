# Pages and reorderable cards

SimpleCommon supplies a value-type page layout, a UIKit grid, a SwiftUI wrapper of
that grid, shared SwiftUI launcher buttons, default card content in both frameworks,
and composable settings controls.
Apps keep ownership of navigation, persistence, cloud synchronization, and their page catalog.

## Availability

- `SimplePageLayout`, its snapshot, and `SimplePageGridGeometry`: every package platform.
- `SimplePageCard` and `SimplePageGridButton`: every package platform with SwiftUI.
- `SimplePageGridView`, `SimplePageGrid`, UIKit card content, menus, and settings controls:
  iOS 15 and Mac Catalyst 15 or later. No package deployment target is raised.
- Automatic Duo reserved-region adaptation: build with an iOS 27.1+ SDK and Swift
  6.4 or later, running iOS 27.1 or later. Older compilers use the ordinary adaptive layout.

No additional dependencies, entitlements, or host-app Info.plist declarations are required.
Dragging reorders locally inside the grid. Cross-app data transfer remains an app feature.

## Layout and identity

Use enum cases, strings, UUIDs, or another small stable `Hashable` ID. Titles, icons,
record availability, and navigation destinations are separate from identity. Dynamic
item shortcuts do not require `CaseIterable`.

```swift
var layout = SimplePageLayout<String>(
    order: ["items", "calendar", "notes", "pages", "settings"],
    visible: ["items", "calendar", "pages"],
    launcherPages: ["items", "calendar", "notes"],
    navigationPages: ["pages", "settings"]
)

layout.setVisible(true, for: "item:\(itemID)") // pin at the beginning
layout.setOnLauncher(true, for: "item:\(itemID)")
let presentation = layout.presentation(tabLimit: 5)
// presentation.pages includes settings rows for hidden pages.
// presentation.tabs supplies the tab bar; presentation.overflow supplies More labels.
```

Hidden tabs retain their position. Tab order and launcher order are independent. The
presentation reserves the last slot for More only after capacity is exceeded and
keeps a navigation entry directly accessible, without saving a device-specific swap.
Use `tabLimit: nil` for unrestricted layouts. `.preferred` keeps the first visible
`navigationPages` entry direct; `.anyVisible` accepts any of them. Hiding the final
navigation entry is rejected. `fallbackNavigationPage` controls recovery when restored
preferences hide every entry.

Keep the complete saved layout when some records are unavailable. Filter only the
presentation and the displayed launcher IDs:

```swift
let available: Set<String> = builtInIDs.union(loadedItemIDs)
let tiles = layout.launcherPages(availablePages: available)
let rows = layout.presentation(tabLimit: 5) { id in
    available.contains(id) && (builtInIDs.contains(id) || layout.isVisible(id))
}
layout.moveTabs(from: offsets, to: destination, in: rows)
layout.setLauncherOrder(proposed, from: initial, availablePages: available)
```

Both edits retain unavailable IDs in their original slots and reject stale source
orders. Tab moves also reject stale visibility and use List/onMove destination
semantics. `remove(_:)` is an explicit permanent removal, intended for records the
app knows were deleted. Availability changes must not call it.

## SwiftUI

```swift
SimplePageGrid(layout.launcherPages) { id in
    SimplePageGridButton(action: { navigation.open(id) }) {
        icon(for: id) // an asset, symbol, custom icon, or live record view
    } title: {
        Text(title(for: id))
    } supplement: {
        badge(for: id)
    }
    .accessibilityIdentifier("launch-page-\(id)")
    .contextMenu {
        Button(layout.isVisible(id) ? "Hide from Tabs" : "Show in Tabs") {
            layout.setVisible(!layout.isVisible(id), for: id)
        }
        .disabled(layout.isVisible(id) && !layout.canHide(id))
    }
}
.onReorder { initial, proposed in
    layout.setLauncherOrder(proposed, from: initial)
}
.pageGridRevision(activePairingID)
```

Use `SimplePageGridButton` for consistent launcher buttons across apps. Its standard
card uses `SimplePageCard` for the same icon/title spacing, padding, Dynamic Type
typography, and secondary supplementary content. It supplies plain button styling
and a full-width rectangular tap target. The grid supplies the card background,
corner radius, and drag handle, so these stay consistent with the grid configuration.

For a title and SF Symbol, use the Button-style convenience initializer:

```swift
SimplePageGridButton("Calendar", systemImage: "calendar") {
    navigation.open(.calendar)
}
```

String literals use `LocalizedStringKey` and resolve in the consuming app's bundle;
runtime strings display verbatim. For explicit localization bundles/tables or asset
images, pass `title: Text(...)`, `image: Image(...)`, and `action:`. The icon/title
builders support custom icons and optional supplementary views such as live counts.
An `action:label:` initializer also accepts an existing custom card:

```swift
SimplePageGridButton(action: { navigation.open(id) }) {
    CustomPageCard(page: id)
}
.disabled(!isAvailable(id))
.tint(.purple)
.accessibilityIdentifier("launch-page-\(id)")
```

Standard `.contextMenu`, `.accessibilityLabel`, and `.accessibilityAction` modifiers
work directly on the shared button. Its label can update from SwiftUI state without
changing page IDs, and drag handles remain the grid's responsibility.

The grid content builder accepts any SwiftUI view, including `Button`, `NavigationLink`,
custom backgrounds, controls, and `.contextMenu`. SwiftUI content owns its accessibility
by default; use standard `.accessibilityLabel`, `.accessibilityIdentifier`, and
`.accessibilityAction` modifiers on those views. The full parent environment is
forwarded to the hosted content. Stable
IDs retain hosted SwiftUI state during content refreshes; keep durable state in the
app's model because offscreen collection cells are reused. Changes to a card's own
SwiftUI state can grow or shrink its row and the grid's content size without an
explicit apply. `.disabled(true)` disables moving and whole-card selection as well as
the SwiftUI controls. The layout follows the SwiftUI layout-direction environment.

Reordering is optional. An array-backed grid without `.onReorder` has no drag handles
or accessibility move actions. Like List's `.onMove(perform:)`,
`.onReorder(perform: nil)` disables moving. The callback receives the initial and
proposed displayed ID arrays; validate and persist atomically, then return `true` to
accept or `false` to restore the latest order. This works with @State, observable
models, custom Bindings, and store/reducer architectures.

For a simple ordered array, `SimplePageGrid($ids) { ... }` enables reordering and
updates the binding automatically, rejecting a move if the binding changed in the
meantime. An explicit `.onReorder` replaces that automatic commit; passing `nil`
disables it. Metadata is read again on every apply, so a new
title, icon, or badge does not require changing IDs or order.

Additional grid modifiers preserve the UIKit capabilities:

| Modifier | Purpose |
| --- | --- |
| `.pageGridConfiguration(configuration)` | Shared layout, spacing, appearance, and handle configuration. |
| `.pageGridRevision(scopeID)` | Reject a move from a previous account/pairing without resetting card state. |
| `.pageReorderDisabled { id in ... }` | Prevent dragging particular cards; other cards can still move around them. |
| `.pageGridReservedRegions { view in ... }` | Custom viewport-local exclusions; `nil` restores automatic Duo adaptation. |
| `.onSelect { id in ... }` | Optional whole-card selection, with cell accessibility grouping by default. |
| `.pageAccessibilityLabel { id in ... }` | Accessibility label for the UIKit cell when grouping whole-card selection. |
| `.pageAccessibilityIdentifier { id in ... }` | Accessibility identifier for the UIKit cell. |
| `.pageAccessibilityActions { id in ... }` | Additional UIKit accessibility actions. |
| `.pageContextMenu { id in ... }` | UIKit menu interoperability. |

Apply grid-specific modifiers before general view modifiers such as `.padding`.
For individually accessible controls alongside `.onSelect`, set
`groupsCardAccessibility = false` in the grid configuration.

## UIKit

```swift
let grid = SimplePageGridView<PageID>()
grid.configureCell = { cell, id in
    cell.contentConfiguration = SimplePageCardContentConfiguration(
        title: title(for: id), image: image(for: id), subtitle: status(for: id)
    )
}
grid.pageAccessibilityLabel = { title(for: $0) }
grid.pageAccessibilityIdentifier = { "launch-page-\($0.rawValue)" }
grid.onSelect = { navigation.open($0) }
grid.onReorder = { initial, proposed in
    model.commitLauncherOrder(proposed, from: initial)
}
grid.apply(ids, revision: scopeID)
```

`configureCell` may install any `UIContentConfiguration` or custom views and override
the default background/accessibility properties. The grid owns the collection
delegate and data source; use its callbacks rather than replacing them. `contextMenu`
and `additionalAccessibilityActions` preserve app-specific operations. `canReorder`
can disable moving particular cards. A reorder callback must atomically validate,
persist, and return whether the proposed order was accepted.

## Dragging, accessibility, and Duo

When reordering is enabled, the default 44-point trailing handle starts interactive
movement immediately. The rest of the card remains available for taps, context menus,
and embedded controls.
Setting `showsReorderHandle = false` uses a whole-card long press instead. Move Earlier
and Move Later are always supplied when reordering is enabled, with labels callers
can localize or replace through `SimplePageGridConfiguration`.

The UIKit implementation powers both APIs. It reads active division and occlusion
regions in `layoutSubviews`, so UIKit invalidates the layout when they change. Region
frames already include recommended interaction margins. Vertical divisions produce
columns on each side, including unequal pane widths and one column per pane at
accessibility text sizes. Vertical regions touching an edge trim the usable column
space. Region orientation uses the fraction of the viewport covered on each axis,
so tall bottom occlusions in narrow windows preserve the space above them, and wide
side occlusions in short windows preserve columns beside them.
When every row fits through every clear pane, the grid leaves a viewport-following
gap around horizontal divisions/occlusions and reserves enough range to bring each row
into the first clear pane as the gap moves. Otherwise, the entire grid keeps stable
content positions and enough scroll range to read all cards through the largest clear
pane, including cards after a large row and regions touching the top or bottom edge.
One logical ID order spans the entire grid, allowing movement between panes. Relayout preserves
the first visible card's vertical position when possible; an active drag is canceled
safely if the geometry changes. RTL reverses visual columns and moves the handle.

The geometry supports fixed/adaptive columns, custom spacing/insets, measured
multiline card heights, and accessibility sizing. `reservedRegionProvider` (UIKit)
or `.pageGridReservedRegions` (SwiftUI) can supply custom viewport-local exclusions or
deterministic previews. Call `setNeedsLayout()` when a native provider's result changes.
The renderer accounts for safe areas and scroll-view content insets in both layout
directions, including when automatic inset adjustment is disabled.

Content updates arriving during a drag are deferred until its transaction completes.
If the displayed IDs or scope revision changed, the old drag is rejected and the
latest order is restored. Always pass an account/pairing/scene revision when the
same IDs can appear in different scopes.

## Settings

`SimplePageSettingsSection` takes a layout Binding, optional capacity/availability
filter, and caller-supplied rows (including NavigationLinks). It provides edit mode,
Hidden/More indicators, and stale-reorder restoration. Its footer builder receives
the current presentation and editing state, allowing each app's capacity explanation.
For account/pairing-specific settings, attach `.id(scopeID)` to the section to cancel
an in-progress List interaction when switching scopes.
`SimplePageVisibilityToggle` can be placed beside any page-specific settings; the
app supplies explanatory footers and accessibility identifiers.

## Persistence and migration

For new storage, encode `layout.snapshot` with JSONEncoder, and restore with
`SimplePageLayout(restoring: snapshot, defaults: defaults)`. The snapshot excludes
UI and navigation policy. Restoring preserves unknown/unavailable IDs, intentional
tile removals, and visibility, while incorporating newly introduced default pages.
String IDs are useful when older app versions must retain newer IDs.

All three existing apps use `-hidden,visible|tile,order`. Keep their existing keys
and IDs with the legacy adapter:

```swift
let layout = SimplePageLayout(
    legacyRawValue: saved,
    defaults: defaults,
    pageForID: PageID.init(rawValue:),
    isLauncherPage: { $0 != .pages && $0 != .settings }
)
let saved = try layout.legacyRawValue { $0.rawValue }
```

The parser ignores duplicate IDs and IDs the app's decoder rejects. Dynamic ID
decoders should accept valid shortcuts even while their records are unavailable.
Legacy IDs must be nonempty, cannot begin with `-`, and cannot contain commas,
vertical bars, or newlines; encoding throws rather than silently corrupting them.
The Codable snapshot has no such delimiter restriction.

### AFT

- Keep TabSelection, feature destinations, CloudSettings, and the current stored string.
- Configure all enum cases, existing default visible pages/tiles, navigation pages
  `[.pages, .settings]`, and the default `.preferred` policy.
- Retain its existing TabViewCustomization migration, applying each resolved
  visibility to the shared model. Keep the historical Settings `debug` identifier.
- Replace PagesView's grid with the SwiftUI wrapper; preserve its select-tab versus
  push-destination callback and its toolbar Settings/dismiss behavior.
- The package includes the existing AFT ordering regressions exercised through a
  thin shared-model adapter, including compact More swaps and hidden-row moves.

### NetUtils

- Keep ScreenId, selected-screen persistence, Settings routes, and fold/window logic
  outside Pages. Use pageID for the legacy adapter and existing default visible pages.
- Pass its computed tab capacity to `presentation(tabLimit:)` and use `setTabs` for
  sidebar customization. Both flows preserve a reachable navigation entry.
- Replace BookLayoutRegions/PageTileDropDelegate with the shared SwiftUI grid. Keep
  dynamic icons/titles, host-specific settings, and its Settings sheet/tab behavior.

### ChainOfCustody

- Keep AppTab (including `.item(UUID)`), PairingTabLayouts, scope merging, legacy
  fallback tabs, TCA preferences/actions, PageNavigation, and editor/history ownership.
- Use `.anyVisible` navigation policy, navigation pages `[.pages, .settings]`,
  `fallbackNavigationPage: .settings`, and `missingTilesFollowTabOrder: true` for its
  legacy decoder. Its dynamic AppTab decoder must continue accepting unloaded IDs.
- Supply the full saved layout to subset edits; filter using available pairing
  items only when producing rows/tiles. Keep its special legacy pin-insertion/cloud
  merge policy in PairingTabLayouts until migrated and tested in that app.
- Replace LauncherGrid with either entry point. Its live item icon can be supplied
  as SwiftUI card content, with app store values inherited from the parent environment.
- Pass the pairing/scope revision to the grid and persist reorder actions through
  the existing reducer. Keep deep links, tab host lifetimes, and More transitions in
  their current app features.

The example app includes both UIKit and SwiftUI launchers, a live custom card, tab
visibility menus, and settings. These package changes do not migrate any consuming
app automatically; each migration must run that app's native navigation, lifecycle,
reordering, persistence, and device-specific regression coverage before replacing its grid.

## Validation

The package tests cover layout persistence, overflow ordering, unavailable shortcuts,
stale edits, fold geometry, and AFT's existing ordering regressions. iOS renderer tests
also cover native handle movement across panes, scope changes during a drag, VoiceOver
reordering, inherited environments, captured SwiftUI state, and content refreshes.
Regression coverage also checks live row growth/shrinkage, edge exclusions, and
moving either navigation entry into More with `.anyVisible`.
Safe-area changes are checked in both layout directions and with explicit content
insets; oversized cards are checked for reachable content around horizontal regions.
Catalyst's hostless package runner skips window-based renderer tests; those need an
app test host. The example was also checked in the Duo simulator with active vertical
and horizontal folds, unfolding, cross-pane dragging, and a live custom card update.
