# Pages and reorderable cards

SimpleCommon supplies a value-type page layout, a UIKit grid, a SwiftUI wrapper of
that grid, shared SwiftUI launcher buttons, default card content in both frameworks,
and composable settings controls.
Apps keep ownership of navigation, persistence, cloud synchronization, and their page catalog.

## Availability

- `SimplePageLayout`, its snapshot, and `SimplePageGridGeometry`: every package platform.
- `SimplePageCard`, `SimplePageGridButton`, placement toggles/buttons, and
  `SimplePageTabVisibilitySection`: every package platform with SwiftUI.
- `SimplePageGridView`, `SimplePageGrid`, UIKit card content/menus, and `SimplePageSettingsSection`:
  iOS 15 and Mac Catalyst 15 or later. No package deployment target is raised.
- Automatic SwiftUI reorder actions and `.pageGridReorderActions()`: iOS 16 and
  Mac Catalyst 16 or later. Whole-card UIKit actions remain available on iOS 15.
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
    tabOrder: ["items", "calendar", "notes", "pages", "settings"],
    visibleTabs: ["items", "calendar", "pages"],
    gridPages: ["items", "calendar", "notes"],
    navigationPages: ["pages", "settings"]
)

layout.setTabVisible(true, for: "item:\(itemID)") // pin at the beginning
layout.setGridVisible(true, for: "item:\(itemID)")
let presentation = layout.presentation(tabLimit: 5)
// presentation.pages includes settings rows for hidden pages.
// presentation.tabs supplies the tab bar; presentation.overflow supplies More labels.
```

Tab placement and Pages grid placement are independent. A page can be in either,
both, or neither. `isTabVisible` / `setTabVisible` affect tab navigation (including
native More); `isGridVisible` / `setGridVisible` affect the Pages grid. Neither setting
determines whether the page exists or can be opened. Apps supply availability separately.
Hidden tabs retain their position. Tab order and grid order are independent. The
presentation reserves the last slot for More only after capacity is exceeded and
keeps a navigation entry directly accessible, without saving a device-specific swap.
Use `tabLimit: nil` for unrestricted layouts. `.preferred` keeps the first available visible
`navigationPages` entry direct; `.anyVisible` accepts any of them. Hiding the final
navigation entry is rejected. `fallbackNavigationPage` controls recovery when restored
preferences hide every entry.

Keep the complete saved layout when some records are unavailable. Filter only the
presentation and the displayed launcher IDs:

```swift
let available: Set<String> = builtInIDs.union(loadedItemIDs)
let tiles = layout.gridPages(availablePages: available)
let rows = layout.presentation(tabLimit: 5) { id in
    available.contains(id) && (builtInIDs.contains(id) || layout.isTabVisible(id))
}
layout.moveTabs(from: offsets, to: destination, in: rows)
layout.setGridOrder(proposed, from: initial, availablePages: available)
```

Both edits retain unavailable IDs in their original slots and reject stale source
orders. Tab moves also reject stale visibility and use List/onMove destination
semantics. `remove(_:)` is an explicit permanent removal, intended for records the
app knows were deleted. Availability changes must not call it.

## SwiftUI

`SimplePageGrid` extends its configured background color through the safe area.
Cards and Edit Pages mode continue to respect safe areas and Duo reserved regions.

```swift
SimplePageGrid(layout: $layout, availablePages: available) { id in
    SimplePageGridButton(action: { navigation.open(id) }) {
        icon(for: id) // an asset, symbol, custom icon, or live record view
    } title: {
        Text(title(for: id))
    } supplement: {
        badge(for: id)
    }
    .accessibilityIdentifier("launch-page-\(id)")
    .contextMenu {
        SimplePageTabVisibilityButton(id, layout: $layout)
        SimplePageGridVisibilityButton(id, layout: $layout)
    }
}
.pageGridRevision(activePairingID)
```

Use `SimplePageGridButton` for consistent launcher buttons across apps. Its standard
card uses `SimplePageCard` for the same icon/title spacing, padding, Dynamic Type
typography, and secondary supplementary content. It supplies plain button styling
and a full-width rectangular tap target. The grid supplies the card background,
corner radius, and editing interaction, so these stay consistent with the grid configuration.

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
changing page IDs, and Edit Pages mode remain the grid's responsibility.

On iOS 16 and later, `SimplePageGridButton` automatically adds the enclosing grid's
Move Earlier/Move Later accessibility actions. For a custom `Button`,
`NavigationLink`, or other primary control, opt in with the same modifier:

```swift
Button { navigation.open(id) } label: {
    CustomPageCard(page: id)
}
.pageGridReorderActions()
.disabled(!isAvailable(id))
```

Actions use the grid's current order, labels, scope, and reorder callback. Boundary
actions disappear as cards move; disabled reordering and per-page permissions are
respected. Existing app-defined accessibility actions remain usable. Apply the
modifier once to the primary control rather than every child in its label. Applying
it to `SimplePageGridButton` is harmless: the button avoids adding duplicates.
Outside a grid it adds no actions. Whole-card selection uses the UIKit cell's actions
instead of duplicating them on hosted SwiftUI controls. Cards without the modifier
retain the UIKit cell's inherited reorder actions, including ordinary `Button` and
`NavigationLink` cards. Adoption is tracked per card and scope, so mixed grids and
switching between control styles preserve actions without duplicates. Apps supporting
iOS 15 can continue supplying their own SwiftUI `.accessibilityAction` modifiers there.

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

Reordering is optional. An array-backed grid without `.onReorder` has no editing mode
or accessibility move actions. Like List's `.onMove(perform:)`,
`.onReorder(perform: nil)` disables moving. The callback receives the initial and
proposed displayed ID arrays; validate and persist atomically, then return `true` to
accept or `false` to restore the latest order. This works with @State, observable
models, custom Bindings, and store/reducer architectures.

`SimplePageGrid(layout: $layout, availablePages: available) { ... }` shows the
available grid entries and automatically commits valid reorders to the latest layout.
It preserves unavailable entries and concurrent tab-placement edits. An explicit
`.onReorder` replaces the automatic commit; `nil` disables it. Store/reducer apps can
use the array initializer plus `.onReorder` to dispatch an atomic, scope-specific edit.

For a simple ordered array, `SimplePageGrid($ids) { ... }` enables reordering and
updates the binding automatically, rejecting a move if the binding changed in the
meantime. An explicit `.onReorder` replaces that automatic commit; passing `nil`
disables it. Metadata is read again on every apply, so a new
title, icon, or badge does not require changing IDs or order.

Additional grid modifiers preserve the UIKit capabilities:

| Modifier | Purpose |
| --- | --- |
| `.pageGridConfiguration(configuration)` | Shared layout, spacing, appearance, and reordering permissions. |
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

Normal scrolling and taps never start a reorder. Long-press a card and choose
Edit Pages to enter editing mode. Movable cards wiggle, dragging anywhere on a card
uses native interactive movement, and Done restores normal interaction. Reduce Motion
disables the wiggle. `handleSize` and `showsReorderHandle` are deprecated and have no
effect. Whole-card
UIKit accessibility and opted-in SwiftUI controls supply Move Earlier and Move Later
when permitted, omitting actions at their respective boundaries. Callers can localize
or replace the labels through `SimplePageGridConfiguration`. Accepted moves publish
the completed layout after the hosted controls' actions update.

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
safely if the geometry changes. RTL reverses visual columns.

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
Native drag commits recheck `allowsReordering` and the dragged card's `canReorder`
permission before calling the app. Revoking either rejects the move and restores
the latest order; other cards can still move around a card that cannot be dragged.
VoiceOver move actions also reject a previous scope or disabled reordering. Content
refreshes within the same scope keep those actions usable.

## Settings

Each app owns a `SimplePageLayout<PageID>` and passes its binding to shared controls.
Grid membership and tab membership have separate controls and bindings:

```swift
SimplePageTabVisibilitySection(page, layout: $layout) { id in
    Text(title(for: id))
}
Section {
    SimplePageGridVisibilityToggle(page, layout: $layout)
}
```

The tab section supplies the protected-navigation explanation using app-provided
`Text` titles. For Pages/Settings, it can explain “Show Settings in the tab bar to hide
Pages.” With multiple alternatives it uses a generic navigation explanation. It never
changes grid placement. For custom sections use `SimplePageTabVisibilityToggle` alone.
Grid controls have no last-navigation-entry restriction.

Ordinary SwiftUI controls can use key-path-backed projections, which preserve binding
transactions and read the latest layout instead of retaining an old copy:

```swift
Toggle("Show in tab bar", isOn: $layout.tabVisibility(for: page))
    .disabled(layout.isTabVisible(page) && !layout.canHideTab(page))
Toggle("Show in Pages grid", isOn: $layout.gridVisibility(for: page))
// Equivalent: $layout[tabVisibility: page] and $layout[gridVisibility: page].
```

`SimplePageTabVisibilityButton` and `SimplePageGridVisibilityButton` provide matching
SwiftUI Menu/contextMenu actions. UIKit has `SimplePageGridMenu.tabVisibility` and
`.gridVisibility`. Each action edits only its own placement.

`SimplePageSettingsSection` takes a layout binding, optional capacity/availability
filter, and caller-supplied rows (including NavigationLinks). It provides edit mode,
Not in Tab Bar/More indicators, and stale-reorder restoration. Its footer builder
receives the presentation and editing state for app-specific capacity explanations.
Use `.pageSettingsEditButtonHidden()` when the surrounding screen owns editing and
`.pageSettingsFilter { id, editing in ... }` to show dynamic shortcut rows only while
editing. That filter is combined with the initializer's availability filter.

When the screen supplies its own `EditButton`, share one edit-mode binding with the
navigation container and list. This keeps the button's Done state and native row
handles synchronized, with a single Edit button on screen:

```swift
@State private var editMode = EditMode.inactive

var body: some View {
    NavigationStack {
        List {
            SimplePageSettingsSection(layout: $layout, tabLimit: 5) { id in
                settingsLink(for: id)
            }
            .pageSettingsEditButtonHidden()
            .id(scopeID)
        }
        .toolbar { EditButton() }
    }
    .environment(\.editMode, $editMode)
}
```

Store/reducer apps can pass a layout value and dispatch edits through `.onMove`:

```swift
SimplePageSettingsSection(layout: layout, including: available.contains) { id in
    settingsLink(for: id)
}
.onMove { offsets, destination, presentation in
    preferences.moveTabs(from: offsets, to: destination, in: presentation, scope: scope)
}
```

The app's `moveTabs` operation must validate `presentation` with the latest layout's
`moveTabs(from:to:in:)`, persist atomically, and return whether the edit was accepted.
The value initializer is read-only until `.onMove` is supplied. `.onMove(perform: nil)`
disables moving and the section's Edit button. For account/pairing-specific settings,
attach `.id(scopeID)` to cancel an in-progress List interaction when switching scopes.

Toggle and menu controls also accept current Boolean state plus `onChange`, allowing
reducers to own mutations without replacing an entire layout:

```swift
SimplePageTabVisibilityToggle(
    isOn: layout.isTabVisible(page), canHide: layout.canHideTab(page)
) { value in
    preferences.setTabVisible(value, for: page, scope: scope)
}
SimplePageGridVisibilityToggle(isOn: layout.isGridVisible(page)) { value in
    preferences.setGridVisible(value, for: page, scope: scope)
}
```

`SimplePageTabVisibilitySection` also accepts a layout value, `onChange`, and a title
builder. The app supplies updated state after each action and enforces layout rules
in its reducer. Standard modifiers supply app-specific accessibility identifiers.

## Selection and availability

`layout.resolvedSelection(selected, including: available.contains)` keeps an available
visible tab selected. Otherwise it chooses an available visible navigation entry,
then the first available visible tab, returning `nil` if none exists. Grid membership
has no effect, and this helper never rewrites saved preferences.

Use it when restoring a selected tab and after tab placement or availability changes:

```swift
selectedTab = layout.resolvedSelection(selectedTab, including: available.contains)
```

The app owns TabView/NavigationStack state, sheets, pushed destinations, and the action
for opening a page that is absent from tab navigation. A grid-only page remains openable.

### Tapping the selected tab

Keep each tab's navigation in a native `NavigationStack`. On iOS 18 and later,
`TabView` supplies the standard selected-tab behavior: tapping the current tab
returns a pushed stack to its root, or scrolls its root content to the top.
`SimplePageGrid` participates in that native scrolling behavior automatically;
no modifier or tab-selection callback is needed. Switching away and back retains
the grid's scroll position and the tab's navigation stack.

SimpleCommon leaves the tab bar delegate and app navigation state alone. Apps can
retain intentional overrides, such as returning a calendar to Today, and remain
responsible for protecting unsaved edits when handling navigation themselves.

## Persistence and migration

For new storage, encode `layout.snapshot` with JSONEncoder, and restore with
`SimplePageLayout(restoring: snapshot, defaults: defaults)`. The snapshot excludes
UI and navigation policy. Restoring preserves unknown/unavailable IDs, intentional
tile removals, and visibility, while incorporating newly introduced default pages.
String IDs are useful when older app versions must retain newer IDs.
The snapshot keeps its existing `order`, `hidden`, and `launcherPages` JSON keys.
An optional `removedGridPages` key remembers explicit removals of grid-only pages,
without adding them to the tab order. It is omitted when empty; older snapshots
remain readable.
The old `order`/`visible`/`launcherPages` initializer and ambiguous visibility APIs remain
available as deprecated forwarding aliases, including `SimplePageVisibilityToggle`
(which has always controlled tab placement). New code should use the explicit names.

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
With a `|` grid section, omitted IDs already present in the saved tab order stay
out of the grid; genuinely new default IDs are added. Older strings without `|`
retain the original default-grid fallback. Grid-only removals use `-ID` tokens
in the grid section, so `pages|-item` keeps `item` out of the grid without making
it a tab. Existing app decoders ignore these new removal tokens; preserving those
removals requires the shared adapter.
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

The example app includes both UIKit and SwiftUI launchers. Its Pages integration
screen switches between shared buttons, opted-in custom controls, plain controls,
and whole-card selection;
persists independent Personal/Work layouts; and exposes grid/tab menus and settings
with screen-owned editing. These package changes do not migrate any consuming
app automatically; each migration must run that app's native navigation, lifecycle,
reordering, persistence, and device-specific regression coverage before replacing its grid.

## Validation

The package tests cover layout persistence, overflow ordering, unavailable shortcuts,
stale edits, fold geometry, and AFT's existing ordering regressions. iOS renderer tests
also cover native editing-mode movement across panes, scope changes during a drag, VoiceOver
reordering, inherited environments, captured SwiftUI state, and content refreshes.
Regression coverage also checks live row growth/shrinkage, edge exclusions, and
moving either navigation entry into More with `.anyVisible`.
Placement regressions cover all four grid/tab combinations, protected navigation
entries, projected binding transactions and concurrent edits, selection fallback
with unavailable pages, existing snapshot keys, filtered settings callbacks, and
layout-backed grid reorder commits. The example's independent switches, protected
tab explanation, and separate menu actions were also verified in the simulator.
Persistence regressions preserve removed default and grid-only cards across both
formats while admitting new defaults. Navigation coverage keeps an available entry
direct when the preferred one is unavailable. VoiceOver tests reject old scopes
and disabled reordering while permitting content refreshes within the same scope.
Safe-area changes are checked in both layout directions and with explicit content
insets; oversized cards are checked for reachable content around horizontal regions.
Catalyst's hostless package runner skips window-based renderer tests; those need an
app test host. The example was also checked in the Duo simulator with active vertical
and horizontal folds, unfolding, cross-pane dragging, and a live custom card update.

The example's shared `SimpleCommonPages` scheme runs `SimpleCommonPagesUITests`.
Tests launch directly into the integration screen with isolated demo defaults reset
between tests. Run it on a phone, then select the Duo test on an iPhone Duo simulator:

```sh
xcodebuild test \
  -project Example/simplecommon.example/simplecommon.example.xcodeproj \
  -scheme SimpleCommonPages \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' \
  -parallel-testing-enabled NO

xcodebuild test \
  -project Example/simplecommon.example/simplecommon.example.xcodeproj \
  -scheme SimpleCommonPages \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -only-testing:SimpleCommonPagesUITests/PagesIntegrationUITests/testDuoBookOpenClosedKeepsOrderAndNavigation \
  -parallel-testing-enabled NO
```

The UI suite performs real card and settings-row drags, relaunches to check saved
order, switches scopes, tests selection and independent placement, and checks
VoiceOver actions on shared buttons, opted-in and plain custom controls, and native
cells after dragging.
These UI tests inspect action-rotor labels; renderer tests invoke the action handlers
and verify accepted/rejected commits. End-to-end VoiceOver custom-action activation
still needs a manual device pass: synthesized simulator activation did not reach the
handler during validation.
VoiceOver automation requires Xcode 27 and iOS 27; those tests skip on older tools or
runtimes. The Duo test requires a hinge-capable simulator, restores its original
angle, and attaches Book/Open/Closed screenshots. It checks order continuity before
a closed-posture relaunch, then tests navigation after that relaunch to avoid the
simulator's pending animation-idle signal after changing displays.
VoiceOver tests restore the service's
original enabled state. The example app itself still supports iOS 16.

### Editing page order

Cards scroll normally without reorder gestures or handles. Long-press a card and choose
**Edit Pages** to make movable cards wiggle. Drag anywhere on a card to rearrange it,
then choose **Done**. Native collection movement supplies the lift, rearrangement and
drop animations. Reduce Motion disables the wiggle. Leaving Pages, changing the scope,
or disabling reordering ends editing. Accessibility move actions remain available.

Layout-backed grids also show a minus control at the top left of each removable card.
Tapping it asks for confirmation before hiding the card from Pages. Cancel keeps the
card; removal preserves its tab and feature data, and Settings can restore it. Cards
close the gap using the collection view's removal animation. The minus target does
not begin a drag, and VoiceOver exposes an equivalent Remove from Pages action.
Array-backed grids opt in with `.onRemove { page in /* persist hiding */ true }`;
UIKit hosts supply `onRemove`. Use `pageRemovalDisabled` or UIKit `canRemove` for
cards that must stay visible. A nil removal action omits the minus control.

UIKit context menus include Edit Pages automatically. Add `SimplePageEditButton()` to
custom SwiftUI card context menus alongside the visibility actions. `SimplePageGrid`
provides the Done toolbar item; UIKit hosts can use `isEditing`, `onEditingChanged`,
and `setEditing(_:)` to provide their own editing controls.
