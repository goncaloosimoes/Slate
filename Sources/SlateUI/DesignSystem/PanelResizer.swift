import AppKit
import SwiftUI

enum SlatePanelResizeDirection {
    case trailing
    case leading

    fileprivate var multiplier: CGFloat {
        switch self {
        case .trailing: 1
        case .leading: -1
        }
    }
}

struct SlatePanelResizer: View {
    @Binding var width: CGFloat

    let range: ClosedRange<CGFloat>
    let direction: SlatePanelResizeDirection

    @Environment(\.slateTheme) private var theme
    @State private var dragStartWidth: CGFloat?
    @State private var isHovered = false
    @State private var isDragging = false

    var body: some View {
        Rectangle()
            .fill(isActive ? theme.accent : theme.palette.border)
            .frame(width: 1)
            .frame(width: 8)
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
                if hovering {
                    NSCursor.resizeLeftRight.set()
                } else if dragStartWidth == nil {
                    NSCursor.arrow.set()
                }
            }
            .gesture(
                // Measure translation in a fixed coordinate space. In the
                // resizer's local space, moving the resizer as its width
                // changes feeds the movement back into `translation` and makes
                // adjacent panels oscillate while dragging.
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        if dragStartWidth == nil {
                            dragStartWidth = width
                            isDragging = true
                            NSCursor.resizeLeftRight.set()
                        }
                        guard let dragStartWidth else { return }
                        let proposed = dragStartWidth + value.translation.width * direction.multiplier
                        let clamped = min(max(proposed, range.lowerBound), range.upperBound)
                        if width != clamped {
                            width = clamped
                        }
                    }
                    .onEnded { _ in
                        dragStartWidth = nil
                        isDragging = false
                        if !isHovered {
                            NSCursor.arrow.set()
                        }
                    }
            )
            .accessibilityLabel("Resize panel")
            .accessibilityAdjustableAction { action in
                let step: CGFloat = 8
                switch action {
                case .increment:
                    width = min(width + step * direction.multiplier, range.upperBound)
                case .decrement:
                    width = max(width - step * direction.multiplier, range.lowerBound)
                @unknown default:
                    break
                }
            }
    }

    private var isActive: Bool {
        isHovered || isDragging
    }
}
