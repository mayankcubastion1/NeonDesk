import AppKit

/// Fits a display name inside the wallpaper, for both LED and typographic themes.
public enum NameLayout {
    public struct LED: Equatable {
        public var pitch: CGFloat
        public var gap: CGFloat
        public var radius: CGFloat
        public var stacked: Bool
        public var first: CGRect
        public var second: CGRect
        public var bounds: CGRect { second.isEmpty ? first : first.union(second) }
    }

    public struct Line: Equatable {
        public var text: String
        public var rect: CGRect
    }

    public struct TypeBlock: Equatable {
        public var fontSize: CGFloat
        public var lines: [Line]
        public var bounds: CGRect { lines.dropFirst().reduce(lines.first?.rect ?? .zero) { $0.union($1.rect) } }
    }

    public static func usesLED(_ scene: RenderScene) -> Bool {
        scene.theme.usesLED && LEDFont.supports(scene.firstName) && LEDFont.supports(scene.lastName)
    }

    static func availableWidth(_ rect: CGRect) -> CGFloat {
        max(1, rect.width - 2 * min(80, rect.width * 0.06))
    }

    public static func led(first: String, second: String, in rect: CGRect) -> LED {
        let scale = min(rect.width / 2560, rect.height / 1664)
        let base = max(11, 17 * scale * (rect.width < 2000 ? 0.92 : 1))
        let available = availableWidth(rect)
        let hasSecond = !second.isEmpty
        func width(_ text: String, _ pitch: CGFloat) -> CGFloat {
            LEDFont.textWidth(text, pitch: pitch, gap: pitch * 0.86)
        }
        let inlineUnit = width(first, 1) + (hasSecond ? 2.2 + width(second, 1) : 0)
        let inlinePitch = min(base, available / max(1, inlineUnit))
        var pitch = inlinePitch
        var stacked = false
        if hasSecond && inlinePitch < base * 0.7 {
            let stackedUnit = max(width(first, 1), width(second, 1))
            // Two 7-row lines plus a 2-row gap must stay in the upper half.
            let stackedPitch = min(base, available / max(1, stackedUnit), rect.height * 0.4 / 16)
            if stackedPitch > inlinePitch * 1.25 {
                pitch = stackedPitch
                stacked = true
            }
        }
        pitch = max(0.1, pitch)
        let height = LEDFont.textHeight(pitch: pitch)
        let w1 = width(first, pitch)
        let w2 = width(second, pitch)
        let r1: CGRect
        let r2: CGRect
        if stacked {
            let bottom = rect.midY - height * 0.05
            r2 = CGRect(x: rect.midX - w2 / 2, y: bottom - height, width: w2, height: height)
            r1 = CGRect(x: rect.midX - w1 / 2, y: r2.minY - pitch * 2 - height, width: w1, height: height)
        } else {
            let space = hasSecond ? pitch * 2.2 : 0
            let x = rect.midX - (w1 + space + w2) / 2
            let y = rect.midY - height * 1.05
            r1 = CGRect(x: x, y: y, width: w1, height: height)
            r2 = hasSecond ? CGRect(x: x + w1 + space, y: y, width: w2, height: height) : .zero
        }
        let radius = pitch >= 11 ? max(2.1, pitch * 0.34) : pitch * 0.34
        return LED(pitch: pitch, gap: pitch * 0.86, radius: radius, stacked: stacked, first: r1, second: r2)
    }

    public static func font(_ size: CGFloat) -> NSFont {
        .systemFont(ofSize: size, weight: .light)
    }

    public static func measure(_ text: String, size: CGFloat) -> CGSize {
        let box = (text as NSString).boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font(size)]
        )
        return CGSize(width: ceil(box.width), height: ceil(box.height))
    }

    private static func fittedSize(_ texts: [String], base: CGFloat, available: CGFloat) -> CGFloat {
        let room = max(1, available - 8)
        var size = base
        for _ in 0..<4 {
            let widest = texts.map { measure($0, size: size).width }.max() ?? 0
            if widest <= room { break }
            size = max(1, floor(size * room / widest * 0.98 * 2) / 2)
        }
        return size
    }

    private static func split(_ text: String) -> [String]? {
        let words = text.split(separator: " ").map(String.init)
        if words.count > 1 {
            let candidates = (1..<words.count).map {
                [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")]
            }
            return candidates.min { abs($0[0].count - $0[1].count) < abs($1[0].count - $1[1].count) }
        }
        return nil
    }

    public static func type(_ text: String, in rect: CGRect) -> TypeBlock {
        let base = min(64, max(40, rect.width * 0.036))
        let available = availableWidth(rect)
        var texts = [text]
        var size = fittedSize(texts, base: base, available: available)
        if size < base * 0.6, let pair = split(text) {
            texts = pair
            size = fittedSize(pair, base: base, available: available)
        }
        // Scripts with tall ascenders or descenders need more room than Latin text.
        let lineHeight = max(size + 8, texts.map { measure($0, size: size).height }.max() ?? 0)
        let x = rect.midX - available / 2
        let top = rect.midY - size * 1.15 - lineHeight * CGFloat(texts.count - 1)
        let lines = texts.enumerated().map { index, line in
            Line(text: line, rect: CGRect(x: x, y: top + lineHeight * CGFloat(index), width: available, height: lineHeight))
        }
        return TypeBlock(fontSize: size, lines: lines)
    }
}
