import SwiftUI
import UIKit
import CoreText

// MARK: - Flags
// The one shared word on flags: the parser that splits the leading
// country emoji off a panel-given name, and the renderer that wears it
// in either the bundled Twemoji face or the platform's own emoji font.

/// The leading-flag split, ported from the Android client's
/// `splitLeadingFlag`: consumes every consecutive regional-indicator
/// pair at the front of the name (after any leading whitespace) and
/// hands back the flags alone in the icon slot, the rest as the title.
/// A name without a leading flag keeps itself whole.
enum ChumpyFlag {
    static func splitLeading(_ raw: String) -> (flag: String?, title: String) {
        let scalars = raw.unicodeScalars
        var index = scalars.startIndex
        // Leading whitespace never counts against the flag.
        while index < scalars.endIndex, scalars[index].properties.isWhitespace {
            index = scalars.index(after: index)
        }
        let flagStart = index
        var flagEnd = index
        var pairs = 0
        while scalars.index(after: flagEnd) < scalars.endIndex {
            let first = scalars[flagEnd]
            let second = scalars[scalars.index(after: flagEnd)]
            guard (0x1F1E6...0x1F1FF).contains(first.value),
                  (0x1F1E6...0x1F1FF).contains(second.value)
            else { break }
            flagEnd = scalars.index(after: scalars.index(after: flagEnd))
            pairs += 1
        }
        guard pairs > 0 else { return (nil, raw) }
        let flag = String(String.UnicodeScalarView(scalars[flagStart..<flagEnd]))
        let title = String(String.UnicodeScalarView(scalars[flagEnd...]))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (flag, title)
    }
}

/// The flag glyph, styled by the Interface page's own toggle: Twemoji's
/// bundled font when it's on, the platform's emoji font when it's off.
/// The toggle is read here directly, so every flag in the app follows
/// the one switch without a prop threaded through every screen.
struct FlagView: View {
    let flag: String
    var fontSize: CGFloat = 20

    @AppStorage("twemojiFlags") private var twemojiFlags = true

    var body: some View {
        Text(flag)
            .font(
                twemojiFlags
                    ? .custom("Twemoji Mozilla", size: fontSize)
                    : .system(size: fontSize)
            )
    }
}

// MARK: - Emoji stickers
// Ported from the Android client's `Flag.kt`: the run of emoji a panel
// packed in front of a profile's name (past any flag) comes off the
// title and rides the region icon's corners as outlined stickers.

/// The rainbow and the trans flags — a leading one leads the name its
/// own way, never a sticker.
private let prideFlagEmojis = ["🏳️‍🌈", "🏳️‍⚧️"]

enum ChumpyEmoji {

    /// The most stickers one region tile carries; the rest of a longer
    /// run stays in the name.
    static let stickerLimit = 8

    /// Splits the run of emoji a panel packed in front of a name (past
    /// any flag) off the name itself: each sticker is one whole emoji
    /// cluster — base, skin tone, variation selectors, ZWJ chains; the
    /// run stops at the first plain character, so emoji inside or at
    /// the end of a name stay part of it. A leading pride flag is not a
    /// sticker — it keeps leading the name.
    static func splitLeading(_ raw: String) -> (stickers: [String], title: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if prideFlagEmojis.contains(where: { trimmed.hasPrefix($0) }) {
            return ([], raw)
        }
        let scalars = trimmed.unicodeScalars
        var stickers: [String] = []
        var index = scalars.startIndex
        while stickers.count < stickerLimit {
            guard let end = clusterEnd(scalars, index) else { break }
            stickers.append(String(String.UnicodeScalarView(scalars[index..<end])))
            index = end
            while index < scalars.endIndex, scalars[index].properties.isWhitespace {
                index = scalars.index(after: index)
            }
        }
        guard !stickers.isEmpty else { return ([], raw) }
        let title = String(String.UnicodeScalarView(scalars[index...]))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (stickers, title)
    }

    /// Where the emoji cluster starting at `index` ends (exclusive), or
    /// nil when no emoji base sits there. Regional indicators are not
    /// emoji here — the flag split owns them.
    private static func clusterEnd(
        _ scalars: String.UnicodeScalarView, _ start: String.UnicodeScalarView.Index
    ) -> String.UnicodeScalarView.Index? {
        guard start < scalars.endIndex else { return nil }
        guard isEmojiBase(scalars[start]) else { return nil }
        var end = scalars.index(after: start)
        loop: while end < scalars.endIndex {
            switch scalars[end].value {
            case 0x200D:
                // The ZWJ binds whatever follows into the same glyph — the
                // next member of the family, the keycap, the flag. A ZWJ
                // at the very end of the name rides alone.
                let after = scalars.index(after: end)
                guard after < scalars.endIndex else { break loop }
                end = scalars.index(after: after)
            case 0x1F3FB...0x1F3FF, 0xFE00...0xFE0F, 0x20E3, 0xE0020...0xE007F:
                // Skin tones, variation selectors, keycaps, and the
                // Scotland/Wales-style tag spellings.
                end = scalars.index(after: end)
            default:
                break loop
            }
        }
        return end
    }

    private static func isEmojiBase(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        // Regional indicators pair into flags; the flag split owns them.
        case 0x1F1E6...0x1F1FF: return false
        // The emoji blocks proper.
        case 0x1F000...0x1FAFF: return true
        // The emoji arrows.
        case 0x2194...0x2199, 0x21A9, 0x21AA: return true
        // Clocks and hourglasses.
        case 0x2300...0x23FF: return true
        // The geometric shapes that are emoji.
        case 0x25A0...0x25FF: return true
        // Symbols and dingbats.
        case 0x2600...0x27BF: return true
        // Stars and thick arrows.
        case 0x2B00...0x2BFF: return true
        // The CJK emoji.
        case 0x3030, 0x303D, 0x3297, 0x3299: return true
        default: return false
        }
    }
}

/// The name's leading emoji scattered around the region tile like
/// stickers, ported from the Android client's `EmojiStickers`: each
/// takes its own corner or edge midpoint, thrown with its own slight
/// tilt and nudge — the dice seeded by the emoji itself, so the scatter
/// looks hand-pinned but never shimmers on a re-render. Each wears its
/// white outline ([EmojiStickerRenderer]); the Twemoji toggle is obeyed
/// the way the flags obey it.
struct EmojiStickers: View {
    let emojis: [String]
    /// The tile the stickers scatter around, and the sticker's own box.
    var tile: CGFloat = 40
    var stickerSize: CGFloat = 17

    @AppStorage("twemojiFlags") private var twemojiFlags = true

    /// How far a sticker may drift off its spot, either way.
    private static let jitter: CGFloat = 3
    /// How far a sticker may tilt off level, either way, in degrees.
    private static let tilt: CGFloat = 20

    var body: some View {
        let overhang: CGFloat = 5
        let far = tile - stickerSize + overhang
        let mid = (tile - stickerSize) / 2
        // The spots the stickers take, in the tile's own top-left
        // coordinates, in order: the corners first (top-trailing
        // leading), then the edge midpoints, so a lone sticker sits
        // where a sticker would be pinned — and a crowd of them spreads
        // around the tile instead of piling onto one corner.
        let spots: [(CGFloat, CGFloat)] = [
            (far, -overhang),          // top-trailing
            (-overhang, far),          // bottom-leading
            (-overhang, -overhang),    // top-leading
            (far, far),                // bottom-trailing
            (far, mid),                // trailing edge
            (-overhang, mid),          // leading edge
            (mid, -overhang),          // top edge
            (mid, far),                // bottom edge
        ]
        return ZStack {
            ForEach(Array(emojis.enumerated()), id: \.offset) { index, emoji in
                let (spotX, spotY) = spots[index % spots.count]
                let (dx, dy, tilt) = Self.diceRoll(for: emoji, at: index)
                Image(uiImage: EmojiStickerRenderer.sticker(emoji, twemoji: twemojiFlags, box: stickerSize))
                    .offset(x: spotX - mid + dx, y: spotY - mid + dy)
                    .rotationEffect(.degrees(tilt))
            }
        }
        .frame(width: tile, height: tile)
        .allowsHitTesting(false)
    }

    /// The sticker's own throw of the dice, keyed by what it is and
    /// which of the crowd it is: the same emoji in the same name always
    /// lands the same way. A djb2 hash — Swift's own `hashValue` is
    /// seeded anew every run, and the pieces would shimmer across
    /// restarts.
    private static func diceRoll(for emoji: String, at index: Int) -> (CGFloat, CGFloat, CGFloat) {
        var hash: UInt64 = 5381
        hash = (hash &* 33) &+ UInt64(index)
        for scalar in emoji.unicodeScalars {
            hash = (hash &* 33) &+ UInt64(scalar.value)
        }
        return (
            jitter * pseudoRandom(around: hash &+ 1),
            jitter * pseudoRandom(around: hash &+ 2),
            tilt * pseudoRandom(around: hash &+ 3)
        )
    }

    /// A seed scrambled and folded to −1...1 — no state, no seeding.
    private static func pseudoRandom(around seed: UInt64) -> CGFloat {
        var scrambled = seed
        scrambled ^= scrambled >> 33
        scrambled = scrambled &* 0xFF51_AFD7_ED55_8CCD
        scrambled ^= scrambled >> 33
        return CGFloat(Double(scrambled % 1000) / 500 - 1)
    }
}

/// One emoji drawn as a sticker: the glyph on a small box with a thin
/// white outline around it, rendered once and cached, so it reads over
/// whatever the tile already shows. Ported from the Android client's
/// `renderSticker`: emoji arrive as color bitmaps, so no paint color
/// can whiten them — the silhouette copies of the glyph's own bitmap do.
enum EmojiStickerRenderer {

    private static let cache = NSCache<NSString, UIImage>()

    /// The sticker glyph's share of its box — a touch tighter than the
    /// flags, so the white outline fits inside the box.
    private static let glyphScale: CGFloat = 0.8
    /// The white outline's width, as a share of the sticker's box.
    private static let outlineScale: CGFloat = 0.07
    /// How many bearings the white silhouette is drawn at; sixteen
    /// makes a smooth ring.
    private static let outlineBearings = 16

    static func sticker(_ emoji: String, twemoji: Bool, box: CGFloat) -> UIImage {
        let key = "\(emoji)|\(twemoji)|\(Int(box))" as NSString
        if let cached = cache.object(forKey: key) { return cached }

        let side = Int(box.rounded())
        let outline = box * outlineScale
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let image = renderer.image { ctx in
            let glyph = glyphBitmap(emoji, twemoji: twemoji, box: box)
            // The silhouette copies go down first, white-tinted; the
            // color glyph lands on top after, re-covering the middle
            // and leaving the white ring around it.
            let silhouette = whiteSilhouette(of: glyph)
            for bearing in 0..<outlineBearings {
                let angle = 2 * CGFloat.pi * CGFloat(bearing) / CGFloat(outlineBearings)
                silhouette.draw(
                    at: CGPoint(x: outline * cos(angle), y: outline * sin(angle))
                )
            }
            glyph.draw(at: .zero)
        }
        cache.setObject(image, forKey: key)
        return image
    }

    /// The emoji alone, centered in its box: the glyph sized in points
    /// like an icon, backed off when it runs wide so the outline keeps
    /// clear of the edges. CoreText draws y-up against UIKit's flipped
    /// context — the flip puts it back, and the optical bounds center
    /// the bitmap glyph precisely, for emoji carry their own metrics.
    private static func glyphBitmap(_ emoji: String, twemoji: Bool, box: CGFloat) -> UIImage {
        let outline = box * outlineScale
        let room = box - outline * 2
        let fontSize = box * glyphScale
        var font = twemoji
            ? (UIFont(name: "Twemoji Mozilla", size: fontSize) ?? .systemFont(ofSize: fontSize))
            : .systemFont(ofSize: fontSize)
        var optical = lineOpticalBounds(emoji, font: font)
        if max(optical.width, optical.height) > room {
            font = font.withSize(fontSize * room / max(optical.width, optical.height))
            optical = lineOpticalBounds(emoji, font: font)
        }
        let side = Int(box.rounded())
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        return renderer.image { ctx in
            let context = ctx.cgContext
            context.saveGState()
            context.translateBy(x: 0, y: box)
            context.scaleBy(x: 1, y: -1)
            context.textPosition = CGPoint(
                x: (box - optical.width) / 2 - optical.minX,
                y: box / 2 - (optical.minY + optical.maxY) / 2
            )
            CTLineDraw(
                CTLineCreateWithAttributedString(
                    NSAttributedString(string: emoji, attributes: [.font: font])
                ),
                context
            )
            context.restoreGState()
        }
    }

    /// The glyph's tight optical box — bitmap emoji report the exact
    /// rectangle they cover.
    private static func lineOpticalBounds(_ emoji: String, font: UIFont) -> CGRect {
        CTLineGetBoundsWithOptions(
            CTLineCreateWithAttributedString(
                NSAttributedString(string: emoji, attributes: [.font: font])
            ),
            .useOpticalBounds
        )
    }

    /// A solid white copy of the glyph: drawn once, then the box filled
    /// sourceIn — the fill lands only where the glyph's own alpha is,
    /// the one way a color bitmap takes a tint.
    private static func whiteSilhouette(of glyph: UIImage) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: glyph.size)
        return renderer.image { ctx in
            glyph.draw(at: .zero)
            ctx.cgContext.setBlendMode(.sourceIn)
            ctx.cgContext.setFillColor(UIColor.white.cgColor)
            ctx.fill(CGRect(origin: .zero, size: glyph.size))
        }
    }
}
