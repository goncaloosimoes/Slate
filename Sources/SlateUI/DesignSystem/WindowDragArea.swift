import AppKit
import SwiftUI

/// An invisible background that lets the window be dragged by its custom header
/// while leaving foreground controls clickable.
public struct WindowDragArea: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSView {
        DragView()
    }

    public func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
}
