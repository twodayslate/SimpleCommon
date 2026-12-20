import Foundation
import CoreGraphics

public enum SimplePageGridColumns: Equatable {
    case fixed(Int)
    case adaptive(minimumWidth: CGFloat, maximumColumns: Int)
}

public struct SimplePageGridInsets: Equatable {
    public var top: CGFloat
    public var leading: CGFloat
    public var bottom: CGFloat
    public var trailing: CGFloat

    public init(top: CGFloat = 16, leading: CGFloat = 16, bottom: CGFloat = 16, trailing: CGFloat = 16) {
        self.top = top; self.leading = leading; self.bottom = bottom; self.trailing = trailing
    }
}

/// Geometry shared by the UIKit renderer and its SwiftUI wrapper. Region frames are
/// viewport-local and already include the system's recommended interaction margins.
public struct SimplePageGridGeometry: Equatable {
    public var columns: SimplePageGridColumns = .fixed(2)
    public var spacing: CGFloat = 12
    public var insets = SimplePageGridInsets()
    public var minimumCardHeight: CGFloat = 108
    public var usesAccessibilitySingleColumn = true

    public init() {}

    /// Computes row-major frames. A vertical division creates columns on either side;
    /// horizontal divisions and occlusions move rows that fit below the final reserved area.
    /// Other rows scroll continuously through the largest clear pane.
    /// Passing a content offset keeps horizontal exclusions attached to the viewport.
    public func frames(itemHeights: [CGFloat], viewport: CGSize, reservedRegions: [CGRect] = [],
                       contentOffset: CGPoint = .zero, isRightToLeft: Bool = false,
                       accessibilitySize: Bool = false) -> (items: [CGRect], contentSize: CGSize) {
        let width = finite(viewport.width)
        let gap = finite(spacing)
        let left = min(width, finite(isRightToLeft ? insets.trailing : insets.leading))
        let right = min(width - left, finite(isRightToLeft ? insets.leading : insets.trailing))
        let end = width - right
        let bounds = CGRect(origin: .zero, size: CGSize(width: width, height: finite(viewport.height)))
        let regions = reservedRegions.filter {
            !$0.isNull && !$0.isInfinite && $0.origin.x.isFinite && $0.origin.y.isFinite &&
            $0.width.isFinite && $0.height.isFinite && $0.width > 0 && $0.height > 0 && $0.intersects(bounds)
        }
        let divisions = regions.filter { $0.height > $0.width && $0.maxX > left && $0.minX < end }
            .sorted { $0.minX < $1.minX }
        var bands: [ClosedRange<CGFloat>] = []
        var cursor = left
        for region in divisions {
            let start = max(left, region.minX)
            if start > cursor { bands.append(cursor...start) }
            cursor = max(cursor, min(end, region.maxX))
        }
        if end > cursor { bands.append(cursor...end) }
        if bands.isEmpty {
            guard divisions.isEmpty else { return ([], CGSize(width: width, height: 0)) }
            bands = [left...end]
        }

        var slots: [(x: CGFloat, width: CGFloat)] = []
        for (bandIndex, band) in bands.enumerated() {
            let available = band.upperBound - band.lowerBound
            let requested: Int
            if accessibilitySize && usesAccessibilitySingleColumn { requested = 1 }
            else {
                switch columns {
                case .fixed(let value):
                    let total = max(1, min(64, value))
                    requested = max(1, total / bands.count + (bandIndex < total % bands.count ? 1 : 0))
                case .adaptive(let minimum, let maximum):
                    let fit = floor((available + gap) / max(1, finite(minimum) + gap))
                    requested = max(1, min(max(1, min(64, maximum)), Int(min(64, fit))))
                }
            }
            let fitting = max(1, Int(min(64, floor((available + gap) / (1 + gap)))))
            let count = min(requested, fitting)
            let cardWidth = max(0, (available - CGFloat(count - 1) * gap) / CGFloat(count))
            for column in 0..<count {
                slots.append((band.lowerBound + CGFloat(column) * (cardWidth + gap), cardWidth))
            }
        }
        if isRightToLeft { slots.reverse() }
        let viewportObstacles = regions.filter { !divisions.contains($0) }.sorted { $0.minY < $1.minY }
        let viewportBottom = max(finite(insets.top), bounds.height - finite(insets.bottom))
        var paneStart = finite(insets.top)
        var largestPane: ClosedRange<CGFloat>?
        func considerPane(endingAt end: CGFloat) {
            guard end > paneStart else { return }
            if end - paneStart > (largestPane.map({ $0.upperBound - $0.lowerBound }) ?? 0) {
                largestPane = paneStart...end
            }
        }
        for obstacle in viewportObstacles where slots.contains(where: { $0.x < obstacle.maxX && $0.x + $0.width > obstacle.minX }) {
            considerPane(endingAt: min(viewportBottom, obstacle.minY))
            paneStart = max(paneStart, obstacle.maxY + gap)
        }
        considerPane(endingAt: viewportBottom)
        let bottomPaneHeight = max(0, viewportBottom - paneStart)
        let obstacles = viewportObstacles.map {
            $0.offsetBy(dx: contentOffset.x, dy: contentOffset.y)
        }
        var items: [CGRect] = []
        var y = finite(insets.top)
        var bottomPadding = finite(insets.bottom)
        var index = 0
        while index < itemHeights.count {
            let row = Array(itemHeights[index..<min(index + slots.count, itemHeights.count)])
            let height = max(finite(minimumCardHeight), row.map(finite).max() ?? 0)
            if !obstacles.isEmpty, let pane = largestPane, height > bottomPaneHeight {
                // A moving gap is safe only if the row can settle below the last
                // obstacle. Otherwise keep positions and scroll range stable so
                // every part of the row can pass through the largest clear pane.
                y = max(y, pane.lowerBound)
                bottomPadding = max(bottomPadding, bounds.height - pane.upperBound)
            } else {
                for obstacle in obstacles {
                    if slots.contains(where: { CGRect(x: $0.x, y: y, width: $0.width, height: height).intersects(obstacle) }) {
                        y = obstacle.maxY + gap
                    }
                }
            }
            for column in row.indices {
                items.append(CGRect(x: slots[column].x, y: y, width: slots[column].width, height: height))
            }
            y += height + gap
            index += row.count
        }
        let height = items.isEmpty ? 0 : y - gap + bottomPadding
        return (items, CGSize(width: width, height: height))
    }
}

private func finite(_ value: CGFloat) -> CGFloat { value.isFinite ? max(0, value) : 0 }
