import AppKit
import NagiCore

/// How the body editor draws text. Colours come from ``Palette``.
///
/// `@MainActor` because these are stored `NSFont` / `NSParagraphStyle` values,
/// which are not `Sendable`; the editor only touches them from the main actor.
@MainActor
enum MarkdownTheme {
    static let font = NSFont.systemFont(ofSize: 15)
    private static let headingFont = NSFont.systemFont(ofSize: 15, weight: .bold)
    private static let codeFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)

    /// 15pt at 1.8. Fixed rather than a multiple: a multiple scales whichever
    /// font a glyph fell back to, so lines would change height as Japanese,
    /// Latin and code mix.
    nonisolated static let lineHeight: CGFloat = 27
    static let paragraphSpacing: CGFloat = 6

    /// The text system puts a taller line's slack above the glyphs. Raising the
    /// baseline by half of it centres the text in its line.
    static let baselineOffset: CGFloat =
        ((lineHeight - (font.ascender - font.descender)) / 2).rounded()

    private static let paragraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = lineHeight
        style.maximumLineHeight = lineHeight
        style.paragraphSpacing = paragraphSpacing
        return style
    }()

    static let bodyColor = Palette.textBody

    static var bodyAttributes: [NSAttributedString.Key: Any] {
        [
            .font: font,
            .foregroundColor: bodyColor,
            .paragraphStyle: paragraphStyle,
            .baselineOffset: baselineOffset,
        ]
    }

    static func color(for token: MarkdownToken) -> NSColor {
        switch token {
        case .heading:                              return Palette.textPrimary
        case .headingMarker, .marker, .linkURL:     return Palette.textFaint
        case .quoteText:                            return Palette.textSecondary
        case .code, .codeBlock, .linkText:          return bodyColor
        }
    }

    static func attributes(for token: MarkdownToken) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [.foregroundColor: color(for: token)]
        switch token {
        case .heading, .headingMarker:
            attributes[.font] = headingFont
        case .code:
            attributes[.font] = codeFont
            attributes[.inlineCodeSurface] = true
        case .codeBlock:
            attributes[.font] = codeFont
        case .linkText:
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        case .marker, .quoteText, .linkURL:
            break
        }
        return attributes
    }
}

extension NSAttributedString.Key {
    /// Marks inline code, which ``MarkdownLayoutManager`` draws on a rounded
    /// surface. `.backgroundColor` can only fill square, line-high boxes.
    static let inlineCodeSurface = NSAttributedString.Key("NagiInlineCodeSurface")
}

/// Draws the rounded surface behind inline code.
final class MarkdownLayoutManager: NSLayoutManager {
    private static let height: CGFloat = 21
    private static let radius: CGFloat = 4

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage, let container = textContainers.first else { return }

        let visible = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        storage.enumerateAttribute(.inlineCodeSurface, in: visible) { value, range, _ in
            guard value != nil else { return }
            // One more on each side: the backticks, which always surround a span
            // of inline code, belong on the surface too.
            let padded = NSIntersectionRange(
                NSRange(location: range.location - 1, length: range.length + 2),
                NSRange(location: 0, length: storage.length)
            )
            let glyphs = glyphRange(forCharacterRange: padded, actualCharacterRange: nil)
            enumerateEnclosingRects(
                forGlyphRange: glyphs,
                withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                in: container
            ) { rect, _ in
                // The rect may include the paragraph spacing below the line, so
                // centre on the line height rather than on the rect.
                let box = NSRect(
                    x: rect.minX + origin.x,
                    y: rect.minY + origin.y + (MarkdownTheme.lineHeight - Self.height) / 2,
                    width: rect.width,
                    height: Self.height
                )
                MainActor.assumeIsolated { Palette.codeSurface.setFill() }
                NSBezierPath(roundedRect: box, xRadius: Self.radius, yRadius: Self.radius).fill()
            }
        }
    }
}
