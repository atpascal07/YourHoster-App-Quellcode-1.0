import SwiftUI
import UIKit

/// Minimaler HTML-Renderer für Hilfe-Artikel wie `htmlSpans()` der
/// Flutter-App: Absätze, Zeilenumbrüche, Listen, Links, fett/kursiv.
enum HtmlText {
    /// Wandelt HTML in ein NSAttributedString (iOS-System-Fonts, fett/kursiv,
    /// Links mit `.link`-Attribut).
    static func attributed(_ html: String) -> NSAttributedString {
        var s = html
            .replacingOccurrences(
                of: "<(script|style)[\\s\\S]*?</\\1>",
                with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: "<br\\s*/?>", with: "\n",
                options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: "</(p|div|li|h[1-6]|tr|ul|ol|table)>", with: "\n",
                options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: "<li[^>]*>", with: "• ",
                options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: "<h[1-6][^>]*>", with: "\n",
                options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: "<strong>|<b>", with: "\u{01}B\u{01}",
                options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: "</strong>|</b>", with: "\u{02}",
                options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: "<em>|<i>", with: "\u{01}I\u{01}",
                options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(
                of: "</em>|</i>", with: "\u{02}",
                options: [.regularExpression, .caseInsensitive])

        // Links: <a …href="U">L</a> → \x03U\x04L\x03
        s = s.replacingOccurrences(
            of: "<a[^>]*href=\"([^\"]+)\"[^>]*>([\\s\\S]*?)</a>",
            with: "\u{03}$1\u{04}$2\u{03}",
            options: [.regularExpression, .caseInsensitive])

        s = stripTags(s)
        s = decode(s)

        let out = NSMutableAttributedString()
        var bold = false
        var italic = false
        var buf = ""

        // Zustände: normaler Text, Link-URL, Link-Label. \x01X\x01 markiert
        // fett (B) / kursiv (I), \x02 schaltet ab (wie Flutter htmlSpans).
        enum Mode { case normal, url, label }
        var mode: Mode = .normal
        var pendingMarker = false
        var urlBuf = ""
        var labelBuf = ""

        func font() -> UIFont {
            let base = UIFont.systemFont(ofSize: 15)
            guard bold || italic else { return base }
            var traits: UIFontDescriptor.SymbolicTraits = []
            if bold { traits.insert(.traitBold) }
            if italic { traits.insert(.traitItalic) }
            if let d = base.fontDescriptor.withSymbolicTraits(traits) {
                return UIFont(descriptor: d, size: 15)
            }
            return base
        }

        func flush() {
            guard !buf.isEmpty else { return }
            out.append(NSAttributedString(
                string: buf, attributes: [.font: font()]))
            buf = ""
        }

        func emitLink() {
            let target = urlBuf
            let text = labelBuf.isEmpty ? target : labelBuf
            flush()
            out.append(NSAttributedString(string: text, attributes: [
                .font: font(),
                .foregroundColor: Brand.accentText,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .link: target
            ]))
            urlBuf = ""
            labelBuf = ""
        }

        for ch in s {
            switch mode {
            case .normal:
                if pendingMarker {
                    pendingMarker = false
                    if ch == "B" { flush(); bold = true; continue }
                    if ch == "I" { flush(); italic = true; continue }
                    if ch == "\u{01}" { continue }
                    buf.append(ch)
                    continue
                }
                if ch == "\u{01}" { flush(); pendingMarker = true }
                else if ch == "\u{02}" {
                    flush(); bold = false; italic = false
                }
                else if ch == "\u{03}" { flush(); mode = .url; urlBuf = "" }
                else { buf.append(ch) }

            case .url:
                if ch == "\u{04}" { mode = .label; labelBuf = "" }
                else if ch == "\u{03}" { mode = .normal }
                else { urlBuf.append(ch) }

            case .label:
                if ch == "\u{03}" { emitLink(); mode = .normal }
                else { labelBuf.append(ch) }
            }
        }
        flush()
        return out
    }

    private static func stripTags(_ h: String) -> String {
        h.replacingOccurrences(of: "<[^>]+>", with: "",
                               options: .regularExpression)
    }

    private static func decode(_ h: String) -> String {
        h.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(
                of: "\\n{3,}", with: "\n\n", options: .regularExpression)
    }
}

/// Selektierbarer, link-klickbarer HTML-Text (Ersatz für
/// `SelectableText.rich(htmlSpans(...))` – Höhe folgt dem Inhalt,
/// Links öffnen sich über `.link`/dataDetector.
struct HtmlTextView: UIViewRepresentable {
    let html: String

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.isEditable = false
        v.isScrollEnabled = false
        v.textContainerInset = .zero
        v.backgroundColor = .clear
        v.dataDetectorTypes = .link
        v.adjustsFontForContentSizeCategory = true
        v.setContentCompressionResistancePriority(.defaultLow,
                                                 for: .horizontal)
        v.attributedText = HtmlText.attributed(html)
        return v
    }

    func updateUIView(_ v: UITextView, context: Context) {
        let text = HtmlText.attributed(html)
        if v.attributedText?.string != text.string {
            v.attributedText = text
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize,
                      uiView: UITextView,
                      context: Context) -> CGSize? {
        let width = proposal.width ?? UIScreen.main.bounds.width
        let size = uiView.sizeThatFits(
            CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(size.height))
    }
}
