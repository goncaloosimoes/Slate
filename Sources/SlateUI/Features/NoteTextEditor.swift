import AppKit
import SwiftUI

/// A request to wrap the current selection in a fenced code block. The unique
/// identifier lets the text view apply the same request only once.
struct CodeInsertionRequest: Equatable, Identifiable {
    let id = UUID()
    let language: String
}

enum CodeLanguage: String, CaseIterable, Identifiable {
    case plain
    case swift
    case python
    case javascript
    case typescript
    case java
    case json
    case sql
    case bash
    case html
    case css

    var id: String { rawValue }

    var fenceTag: String {
        self == .plain ? "" : rawValue
    }

    var displayName: String {
        switch self {
        case .plain: "Plain Code"
        case .swift: "Swift"
        case .python: "Python"
        case .javascript: "JavaScript"
        case .typescript: "TypeScript"
        case .java: "Java"
        case .json: "JSON"
        case .sql: "SQL"
        case .bash: "Shell"
        case .html: "HTML"
        case .css: "CSS"
        }
    }
}

/// SwiftUI wrapper around an `NSTextView` that renders note text with live
/// syntax highlighting and code blocks set in JetBrains Mono.
struct NoteTextEditor: NSViewRepresentable {
    @Binding var text: String
    var fontFamily: NoteFontFamily = .system
    var fontSize: CGFloat = 13
    var lineSpacing: NoteLineSpacing = .comfortable
    var theme: SlateTheme
    var insertionRequest: CodeInsertionRequest?

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        // TextKit 1 is built explicitly so the layout manager can paint the
        // rounded background behind fenced code blocks.
        let storage = NSTextStorage()
        let layoutManager = NoteCodeBlockLayoutManager()
        storage.addLayoutManager(layoutManager)

        let container = NSTextContainer(
            containerSize: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        )
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        layoutManager.addTextContainer(container)

        let textView = NoteEditorTextView(frame: .zero, textContainer: container)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainerInset = .zero
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.isRichText = true
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.delegate = context.coordinator

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.documentView = textView
        textView.frame = NSRect(origin: .zero, size: scrollView.contentSize)

        context.coordinator.textView = textView
        context.coordinator.scrollView = scrollView

        textView.string = text
        context.coordinator.applyHighlight(to: textView, parent: self)

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = context.coordinator.textView else { return }
        context.coordinator.update(textView: textView, parent: self)
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        coordinator.textView?.delegate = nil
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NoteTextEditor
        weak var textView: NoteEditorTextView?
        weak var scrollView: NSScrollView?

        private var lastStyleKey: String?
        private var lastHighlightedText: String?
        private var lastInsertionID: UUID?

        init(_ parent: NoteTextEditor) {
            self.parent = parent
        }

        func update(textView: NoteEditorTextView, parent: NoteTextEditor) {
            self.parent = parent

            if textView.string != parent.text {
                textView.string = parent.text
                textView.setSelectedRange(NSRange(location: 0, length: 0))
                lastHighlightedText = nil
            }

            let styleKey = [
                parent.fontFamily.rawValue,
                String(describing: parent.fontSize),
                parent.lineSpacing.rawValue,
                String(parent.theme.isDark),
                parent.theme.accentChoice.rawValue
            ].joined(separator: "|")

            if styleKey != lastStyleKey || lastHighlightedText != textView.string {
                applyHighlight(to: textView, parent: parent)
            }

            if let request = parent.insertionRequest, request.id != lastInsertionID {
                lastInsertionID = request.id
                insertCodeBlock(request, into: textView)
            }
        }

        func applyHighlight(to textView: NoteEditorTextView, parent: NoteTextEditor) {
            guard let storage = textView.textStorage else { return }
            let palette = NoteSyntaxHighlighter.palette(for: parent.theme)
            let blocks = NoteSyntaxHighlighter.highlight(
                textStorage: storage,
                fontFamily: parent.fontFamily,
                fontSize: parent.fontSize,
                lineSpacing: parent.lineSpacing,
                theme: parent.theme
            )

            textView.codeBlocks = blocks
            if let layoutManager = textView.layoutManager as? NoteCodeBlockLayoutManager {
                layoutManager.codeBlocks = blocks
                layoutManager.codeBlockBackground = palette.codeBlockBackground
                layoutManager.codeBlockBorder = palette.codeBlockBorder
            }
            textView.insertionPointColor = palette.textPrimary
            textView.selectedTextAttributes = [
                .backgroundColor: NSColor(parent.theme.accent.opacity(parent.theme.isDark ? 0.30 : 0.22))
            ]

            updateTypingAttributes(for: textView, parent: parent, blocks: blocks)

            let fullRange = NSRange(location: 0, length: storage.length)
            textView.layoutManager?.invalidateDisplay(forCharacterRange: fullRange)
            textView.needsDisplay = true

            lastStyleKey = [
                parent.fontFamily.rawValue,
                String(describing: parent.fontSize),
                parent.lineSpacing.rawValue,
                String(parent.theme.isDark),
                parent.theme.accentChoice.rawValue
            ].joined(separator: "|")
            lastHighlightedText = textView.string
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NoteEditorTextView else { return }
            parent.text = textView.string
            applyHighlight(to: textView, parent: parent)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NoteEditorTextView else { return }
            updateTypingAttributes(for: textView, parent: parent, blocks: textView.codeBlocks)
        }

        private func updateTypingAttributes(
            for textView: NoteEditorTextView,
            parent: NoteTextEditor,
            blocks: [CodeBlockRange]
        ) {
            let selection = textView.selectedRange()
            let isInCode = blocks.contains { block in
                NSLocationInRange(selection.location, block.fullRange)
            }
            if isInCode {
                textView.typingAttributes = NoteSyntaxHighlighter.codeAttributes(
                    fontSize: parent.fontSize,
                    theme: parent.theme
                )
            } else {
                textView.typingAttributes = NoteSyntaxHighlighter.bodyAttributes(
                    fontFamily: parent.fontFamily,
                    fontSize: parent.fontSize,
                    lineSpacing: parent.lineSpacing,
                    theme: parent.theme
                )
            }
        }

        private func insertCodeBlock(_ request: CodeInsertionRequest, into textView: NoteEditorTextView) {
            let selection = textView.selectedRange()
            let source = textView.string as NSString
            let selectedText = source.substring(with: selection)

            let lineRange = source.lineRange(for: NSRange(location: selection.location, length: 0))
            let needsLeadingNewline = selection.location > lineRange.location

            let end = NSMaxRange(selection)
            let trailingText = source.substring(from: min(end, source.length))
            let trailingLine = trailingText
                .split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
                .first
                .map(String.init) ?? ""
            let needsTrailingNewline = !trailingLine.isEmpty

            var block = "```\(request.language)\n"
            let codeOffset = (block as NSString).length
            block += selectedText
            block += "\n```"
            if needsLeadingNewline {
                block = "\n" + block
            }
            if needsTrailingNewline {
                block += "\n"
            }

            let leadingCount = needsLeadingNewline ? 1 : 0
            let codeStart = selection.location + leadingCount + codeOffset

            textView.insertText(block, replacementRange: selection)
            if selectedText.isEmpty {
                textView.setSelectedRange(NSRange(location: codeStart, length: 0))
            } else {
                textView.setSelectedRange(
                    NSRange(location: codeStart, length: (selectedText as NSString).length)
                )
            }
            textView.window?.makeFirstResponder(textView)
            applyHighlight(to: textView, parent: parent)
        }
    }
}

/// Paints a rounded background behind fenced code blocks.
final class NoteCodeBlockLayoutManager: NSLayoutManager {
    var codeBlocks: [CodeBlockRange] = []
    var codeBlockBackground: NSColor = .clear
    var codeBlockBorder: NSColor = .clear

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard !codeBlocks.isEmpty,
              let container = textContainers.first,
              let storageLength = textStorage?.length else { return }

        for block in codeBlocks {
            guard block.codeRange.length > 0,
                  NSMaxRange(block.codeRange) <= storageLength else { continue }

            let glyphRange = self.glyphRange(forCharacterRange: block.codeRange, actualCharacterRange: nil)
            guard NSIntersectionRange(glyphRange, glyphsToShow).length > 0 else { continue }

            let textBounds = boundingRect(forGlyphRange: glyphRange, in: container)
            guard textBounds.height > 0 else { continue }

            let rect = NSRect(
                x: origin.x,
                y: textBounds.minY + origin.y - 7,
                width: container.size.width,
                height: textBounds.height + 14
            )
            let path = NSBezierPath(
                roundedRect: rect.insetBy(dx: 0.5, dy: 0.5),
                xRadius: 8,
                yRadius: 8
            )
            codeBlockBackground.setFill()
            path.fill()
            codeBlockBorder.setStroke()
            path.lineWidth = 1
            path.stroke()
        }
    }
}

final class NoteEditorTextView: NSTextView {
    var codeBlocks: [CodeBlockRange] = []
}
