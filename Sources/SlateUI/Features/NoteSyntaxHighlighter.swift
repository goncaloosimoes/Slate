import AppKit
import SwiftUI

struct CodeBlockRange: Equatable {
    let fullRange: NSRange
    let codeRange: NSRange
    let language: String
}

enum NoteSyntaxHighlighter {
    struct Palette {
        let textPrimary: NSColor
        let textMuted: NSColor
        let fenceColor: NSColor
        let keyword: NSColor
        let string: NSColor
        let comment: NSColor
        let number: NSColor
        let typeName: NSColor
        let inlineCodeText: NSColor
        let inlineCodeBackground: NSColor
        let codeBlockBackground: NSColor
        let codeBlockBorder: NSColor

        init(theme: SlateTheme) {
            let p = theme.palette
            textPrimary = NSColor(p.textPrimary)
            textMuted = NSColor(p.textTertiary)
            fenceColor = NSColor(p.textTertiary)
            inlineCodeText = NSColor(theme.accent)
            inlineCodeBackground = NSColor(theme.accent.opacity(theme.isDark ? 0.14 : 0.10))
            codeBlockBackground = NSColor(p.raised)
            codeBlockBorder = NSColor(p.borderStrong)

            if theme.isDark {
                keyword = NSColor(hex: "#C792EA")
                string = NSColor(hex: "#89CA78")
                comment = NSColor(hex: "#6B7380")
                number = NSColor(hex: "#E5C07B")
                typeName = NSColor(hex: "#61AFEF")
            } else {
                keyword = NSColor(hex: "#7C3AED")
                string = NSColor(hex: "#15803D")
                comment = NSColor(hex: "#6B7280")
                number = NSColor(hex: "#B45309")
                typeName = NSColor(hex: "#0369A1")
            }
        }
    }

    private static let keywordRegex = try! NSRegularExpression(
        pattern: #"\b(func|let|var|struct|class|enum|protocol|extension|import|return|if|else|switch|case|default|for|while|in|guard|defer|try|catch|throw|throws|async|await|actor|public|private|internal|fileprivate|protected|static|override|mutating|init|self|super|true|false|nil|null|None|True|False|def|from|as|with|yield|lambda|const|function|export|interface|type|new|final|abstract|extends|implements|package|void|int|boolean|double|float|long|char|byte|short|this|do|break|continue|finally|instanceof|synchronized|volatile|transient|native|assert|record|sealed|permits|SELECT|FROM|WHERE|INSERT|INTO|VALUES|UPDATE|SET|DELETE|JOIN|ON|GROUP|ORDER|BY|LIMIT|AND|OR|NOT|CREATE|TABLE)\b"#
    )
    private static let typeRegex = try! NSRegularExpression(pattern: #"\b[A-Z][A-Za-z0-9_]*\b"#)
    private static let numberRegex = try! NSRegularExpression(pattern: #"\b\d+(?:\.\d+)?\b"#)
    private static let stringRegex = try! NSRegularExpression(pattern: #""(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'"#)
    private static let lineCommentRegex = try! NSRegularExpression(pattern: #"(?://|#|--).*$"#, options: [.anchorsMatchLines])
    private static let blockCommentRegex = try! NSRegularExpression(pattern: #"/\*[\s\S]*?\*/"#)
    private static let inlineCodeRegex = try! NSRegularExpression(pattern: #"`[^`\n]+`"#)

    static func palette(for theme: SlateTheme) -> Palette {
        Palette(theme: theme)
    }

    static func codeFontSize(for fontSize: CGFloat) -> CGFloat {
        max(11, (fontSize - 1).rounded())
    }

    static func bodyFont(family: NoteFontFamily, size: CGFloat) -> NSFont {
        family.nsFont(size: size)
    }

    static func codeFont(size: CGFloat) -> NSFont {
        NoteTypography.jetBrainsMono(size: codeFontSize(for: size))
    }

    static func bodyParagraphStyle(lineSpacing: NoteLineSpacing) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing.extraPoints
        style.paragraphSpacing = 2
        return style
    }

    static func codeParagraphStyle() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 0
        style.headIndent = 14
        style.firstLineHeadIndent = 14
        style.tailIndent = -14
        return style
    }

    static func fenceParagraphStyle() -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        // Leave room for the code block's rounded background, which bleeds a
        // few points above and below the code lines.
        style.paragraphSpacingBefore = 8
        style.paragraphSpacing = 8
        return style
    }

    static func bodyAttributes(
        fontFamily: NoteFontFamily,
        fontSize: CGFloat,
        lineSpacing: NoteLineSpacing,
        theme: SlateTheme
    ) -> [NSAttributedString.Key: Any] {
        [
            .font: bodyFont(family: fontFamily, size: fontSize),
            .foregroundColor: palette(for: theme).textPrimary,
            .paragraphStyle: bodyParagraphStyle(lineSpacing: lineSpacing)
        ]
    }

    static func codeAttributes(fontSize: CGFloat, theme: SlateTheme) -> [NSAttributedString.Key: Any] {
        [
            .font: codeFont(size: fontSize),
            .foregroundColor: palette(for: theme).textPrimary,
            .paragraphStyle: codeParagraphStyle()
        ]
    }

    /// Finds all fenced code blocks (` ```lang ... ``` `) in `text`.
    static func findCodeBlocks(in text: String) -> [CodeBlockRange] {
        let nsText = text as NSString
        let length = nsText.length
        guard length > 0 else { return [] }

        var blocks: [CodeBlockRange] = []
        var lineStart = 0
        var openFenceStart: Int?
        var openContentStart: Int?
        var openLanguage = ""

        while lineStart < length {
            let lineRange = nsText.lineRange(for: NSRange(location: lineStart, length: 0))
            let rawLine = nsText.substring(with: lineRange)
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)

            if trimmed.hasPrefix("```") {
                if let fenceStart = openFenceStart, let contentStart = openContentStart {
                    let fullRange = NSRange(location: fenceStart, length: NSMaxRange(lineRange) - fenceStart)
                    let codeLen = max(0, lineRange.location - contentStart)
                    let codeRange = NSRange(location: contentStart, length: codeLen)
                    blocks.append(CodeBlockRange(fullRange: fullRange, codeRange: codeRange, language: openLanguage))
                    openFenceStart = nil
                    openContentStart = nil
                    openLanguage = ""
                } else {
                    openFenceStart = lineRange.location
                    openContentStart = NSMaxRange(lineRange)
                    openLanguage = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
            }

            lineStart = NSMaxRange(lineRange)
        }

        // Unclosed fence: style to end of document while typing.
        if let fenceStart = openFenceStart, let contentStart = openContentStart {
            let fullRange = NSRange(location: fenceStart, length: length - fenceStart)
            let codeRange = NSRange(location: contentStart, length: max(0, length - contentStart))
            blocks.append(CodeBlockRange(fullRange: fullRange, codeRange: codeRange, language: openLanguage))
        }

        return blocks
    }

    /// Applies normal text typography and JetBrains Mono + syntax highlighting
    /// to fenced code blocks in `textStorage`.
    @discardableResult
    static func highlight(
        textStorage: NSTextStorage,
        fontFamily: NoteFontFamily,
        fontSize: CGFloat,
        lineSpacing: NoteLineSpacing,
        theme: SlateTheme
    ) -> [CodeBlockRange] {
        let text = textStorage.string
        let fullRange = NSRange(location: 0, length: textStorage.length)
        let palette = palette(for: theme)

        let bodyFont = bodyFont(family: fontFamily, size: fontSize)
        let codeFont = codeFont(size: fontSize)
        let bodyParagraph = bodyParagraphStyle(lineSpacing: lineSpacing)
        let codeParagraph = codeParagraphStyle()
        let fenceParagraph = fenceParagraphStyle()

        let blocks = findCodeBlocks(in: text)

        textStorage.beginEditing()
        if fullRange.length > 0 {
            textStorage.setAttributes([
                .font: bodyFont,
                .foregroundColor: palette.textPrimary,
                .paragraphStyle: bodyParagraph
            ], range: fullRange)
        }

        // Inline code outside fenced code blocks.
        let inlineMatches = inlineCodeRegex.matches(in: text, range: fullRange)
        for match in inlineMatches {
            let insideBlock = blocks.contains { NSIntersectionRange($0.fullRange, match.range).length > 0 }
            guard !insideBlock else { continue }
            textStorage.addAttributes([
                .font: codeFont,
                .foregroundColor: palette.inlineCodeText,
                .backgroundColor: palette.inlineCodeBackground
            ], range: match.range)
        }

        // Fenced code blocks: JetBrains Mono + syntax highlighting.
        for block in blocks {
            guard block.fullRange.location + block.fullRange.length <= textStorage.length else { continue }

            textStorage.addAttributes([
                .font: codeFont,
                .foregroundColor: palette.fenceColor,
                .paragraphStyle: codeParagraph
            ], range: block.fullRange)

            // The opening and closing fences are metadata, not code: keep them
            // flush with the body text and visually quiet.
            let openingFenceRange = NSRange(
                location: block.fullRange.location,
                length: max(0, block.codeRange.location - block.fullRange.location)
            )
            let closingFenceRange = NSRange(
                location: NSMaxRange(block.codeRange),
                length: max(0, NSMaxRange(block.fullRange) - NSMaxRange(block.codeRange))
            )
            if openingFenceRange.length > 0 {
                textStorage.addAttribute(.paragraphStyle, value: fenceParagraph, range: openingFenceRange)
            }
            if closingFenceRange.length > 0 {
                textStorage.addAttribute(.paragraphStyle, value: fenceParagraph, range: closingFenceRange)
            }

            let codeRange = block.codeRange
            guard codeRange.length > 0 else { continue }

            textStorage.addAttribute(.foregroundColor, value: palette.textPrimary, range: codeRange)

            let stringRanges = stringRegex.matches(in: text, range: codeRange).map(\.range)
            let commentRanges = (lineCommentRegex.matches(in: text, range: codeRange).map(\.range)
                + blockCommentRegex.matches(in: text, range: codeRange).map(\.range))
                .filter { candidate in
                    !stringRanges.contains { NSIntersectionRange($0, candidate).length > 0 }
                }

            let protectedRanges = stringRanges + commentRanges

            func isProtected(_ range: NSRange) -> Bool {
                protectedRanges.contains { NSIntersectionRange($0, range).length > 0 }
            }

            for match in typeRegex.matches(in: text, range: codeRange) where !isProtected(match.range) {
                textStorage.addAttribute(.foregroundColor, value: palette.typeName, range: match.range)
            }
            for match in numberRegex.matches(in: text, range: codeRange) where !isProtected(match.range) {
                textStorage.addAttribute(.foregroundColor, value: palette.number, range: match.range)
            }
            for match in keywordRegex.matches(in: text, range: codeRange) where !isProtected(match.range) {
                textStorage.addAttribute(.foregroundColor, value: palette.keyword, range: match.range)
            }
            for range in stringRanges {
                textStorage.addAttribute(.foregroundColor, value: palette.string, range: range)
            }
            for range in commentRanges {
                textStorage.addAttribute(.foregroundColor, value: palette.comment, range: range)
            }
        }

        textStorage.endEditing()
        return blocks
    }
}
