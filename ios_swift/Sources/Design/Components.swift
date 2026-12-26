import SwiftUI
import UIKit

// ── Formatierer – identische Logik wie `formatters.dart` / `app.js` ──────────

func formatBytes(_ b: Double) -> String {
    if b < 1024 * 1024 { return "\(Int((b / 1024).rounded())) KB" }
    if b < 1024 * 1024 * 1024 { return "\(Int((b / (1024 * 1024)).rounded())) MB" }
    let g = String(format: "%.1f", b / (1024 * 1024 * 1024))
    return "\(g.replacingOccurrences(of: ".", with: ",")) GB"
}

func formatUptime(_ seconds: Double) -> String {
    let s = Int(seconds.rounded())
    let d = s / 86400, h = (s % 86400) / 3600, m = (s % 3600) / 60
    if d > 0 { return "\(d) T \(h) Std" }
    if h > 0 { return "\(h) Std \(m) Min" }
    return "\(m) Min"
}

/// Server-Status-Tabellen – wie `kServerStates`/`serverStateColor`.
func serverStateLabel(_ state: String) -> String {
    switch state {
    case "running": return "Online"
    case "starting": return "Startet …"
    case "stopping": return "Stoppt …"
    case "offline": return "Offline"
    case "installing": return "Wird installiert …"
    case "suspended": return "Pausiert"
    case "unknown": return "…"
    default: return state
    }
}

func serverStateColor(_ state: String) -> Color {
    switch state {
    case "running": return Brand.success
    case "starting", "stopping", "installing": return Brand.info
    case "offline": return Brand.error
    case "suspended": return Brand.warning
    default: return Brand.muted
    }
}

/// Zahl wie `_statusNum`/`_deNum` der Flutter-App (deutsch, Komma).
func deNum(_ v: Double) -> String {
    if v == v.rounded() { return String(Int(v)) }
    return String(v).replacingOccurrences(of: ".", with: ",")
}

func statusNum(_ v: Double) -> String {
    if v == v.rounded() { return String(Int(v)) }
    return String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
}

/// MB/GB-Anzeige der Verlaufs-Serie (`_mb`).
func mbLabel(_ v: Double) -> String {
    if v >= 1024 {
        let g = v / 1024
        let s = g == g.rounded() ? String(Int(g)) : String(format: "%.1f", g)
        return "\(s.replacingOccurrences(of: ".", with: ",")) GB"
    }
    return "\(Int(v.rounded())) MB"
}

// ── Basis-Bausteine (CardBox, SectionTitle, NavRow, StatePill, …) ───────────

/// Karte wie `CardBox`/`_Card` – abgerundete Fläche, volle Breite.
struct CardBox<Content: View>: View {
    var padding: EdgeInsets = EdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18)
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Brand.radiusCard, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
    }
}

/// Abschnittsüberschrift mit optionalem rechten Inhalt.
struct SectionTitle<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    init(_ title: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    init(_ title: String) where Trailing == EmptyView {
        self.title = title
        self.trailing = EmptyView()
    }

    var body: some View {
        HStack {
            Text(title)
                .scaledFont(16, weight: .bold)
                .foregroundStyle(Brand.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.top, 16)
        .padding(.bottom, 8)
    }
}

/// Navigationszeile wie `NavRow` – Icon, Titel, Untertitel, Chevron.
struct NavRow: View {
    let icon: String
    let title: String
    var subtitle: String?
    var danger = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .frame(width: 26)
                    .foregroundStyle(danger ? Brand.error : Color.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .fontWeight(.semibold)
                        .foregroundStyle(danger ? Brand.error : Color.primary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(Brand.muted)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Navigationszeile als Link (für `navigationDestination` des Stacks).
struct NavRowLink<D: Hashable>: View {
    let icon: String
    let title: String
    var subtitle: String?
    let value: D

    var body: some View {
        NavigationLink(value: value) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .frame(width: 26)
                    .foregroundStyle(Color.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.primary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(Brand.muted)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Status-Pille mit Punkt + Text (`.state` der Alt-App).
struct StatePill: View {
    let label: String
    let color: Color

    init(label: String, color: Color) {
        self.label = label
        self.color = color
    }

    init(state: String) {
        self.label = serverStateLabel(state)
        self.color = serverStateColor(state)
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .scaledFont(13, weight: .semibold)
                .foregroundStyle(color)
        }
    }
}

/// Leerzustand wie `EmptyBox`.
struct EmptyBox: View {
    let icon: String
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Brand.muted)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Brand.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}

/// Fehleransicht wie `FailureView`.
struct FailureView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(message)
                .multilineTextAlignment(.center)
            Button("Nochmal versuchen", action: retry)
                .buttonStyle(.bordered)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// ── Toast (wie `showToast`) ─────────────────────────────────────────────────

@MainActor
final class ToastCenter: ObservableObject {
    static let shared = ToastCenter()
    @Published var message: String?
    @Published var isError = false
    private var hideTask: DispatchWorkItem?

    func show(_ msg: String, error: Bool = false) {
        hideTask?.cancel()
        message = msg
        isError = error
        let task = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.message = nil }
        }
        hideTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: task)
    }
}

struct ToastOverlay: ViewModifier {
    @ObservedObject private var toast = ToastCenter.shared

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let msg = toast.message {
                Text(msg)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .foregroundStyle(toast.isError ? Brand.error : Color.primary)
                    .shadow(radius: 6)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast.message)
    }
}

extension View {
    func toastHost() -> some View { modifier(ToastOverlay()) }
}

// ── Dialoge (confirmDlg / askDialog) ────────────────────────────────────────

/// Ein Feld im askDialog-Formular.
struct AskField: Identifiable {
    let name: String
    let label: String
    var type = "text"       // text | password | email | number
    var value = ""
    var id: String { name }
}

/// Zustand für einen Formular-Dialog (wie `askDialog`).
@MainActor
final class AskDialogModel: ObservableObject {
    let title: String
    let text: String
    let fields: [AskField]
    let button: String
    let danger: Bool
    let submit: ([String: String]) async -> Void

    @Published var values: [String: String] = [:]
    @Published var error: String?
    @Published var busy = false
    @Published var visible = false

    init(title: String, text: String = "", fields: [AskField],
         button: String = "OK", danger: Bool = false,
         submit: @escaping ([String: String]) async -> Void) {
        self.title = title
        self.text = text
        self.fields = fields
        self.button = button
        self.danger = danger
        self.submit = submit
        for f in fields { values[f.name] = f.value }
    }

    func run() {
        guard !busy else { return }
        busy = true
        error = nil
        Task { @MainActor in
            await submit(values)
            busy = false
        }
    }
}

/// Vereinfachte Bestätigung (wie `confirmDlg`).
@MainActor
func confirmAsk(title: String, message: String? = nil,
                okLabel: String = "OK") async -> Bool {
    await withCheckedContinuation { cont in
        let alert = UIAlertController(title: title, message: message,
                                   preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in
            cont.resume(returning: false)
        })
        alert.addAction(UIAlertAction(title: okLabel, style: .default) { _ in
            cont.resume(returning: true)
        })
        topViewController()?.present(alert, animated: true)
    }
}

/// Formular-Dialog (wie `askDialog`): liefert die Werte bei OK, nil beim Abbrechen.
/// API-Fehler werden über die zurückgegebene Closure gemeldet.
@MainActor
func formAsk(title: String, text: String = "", fields: [AskField],
             button: String = "OK", danger: Bool = false,
             submit: @escaping ([String: String]) async -> String? = { _ in nil }
        ) async -> [String: String]? {
    await withCheckedContinuation { cont in
        let alert = UIAlertController(title: title, message: text.isEmpty ? nil : text,
                                      preferredStyle: .alert)
        for f in fields {
            alert.addTextField { tf in
                tf.text = f.value
                tf.placeholder = f.label
                tf.isSecureTextEntry = f.type == "password"
                tf.textContentType = f.type == "password" ? .password
                    : f.type == "email" ? .emailAddress : .none
            }
        }
        alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in
            cont.resume(returning: nil)
        })
        alert.addAction(UIAlertAction(title: button,
                                      style: danger ? .destructive : .default) { _ in
            var vals: [String: String] = [:]
            for (i, f) in fields.enumerated() {
                vals[f.name] = alert.textFields?[i].text ?? ""
            }
            Task { @MainActor in
                if let err = await submit(vals) {
                    // Fehler wie im Alt-Dialog: erneut anzeigen mit Meldung.
                    let retry = await formAsk(title: title, text: err, fields: fields.map { f in
                        var f2 = f
                        if let v = vals[f.name] { f2.value = v }
                        return f2
                    }, button: button, danger: danger, submit: submit)
                    cont.resume(returning: retry)
                } else {
                    cont.resume(returning: vals)
                }
            }
        })
        topViewController()?.present(alert, animated: true)
    }
}

func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = scenes.first?.windows.first { $0.isKeyWindow }
    var top = window?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
}

// ── Helper ──────────────────────────────────────────────────────────────────

/// Server-ID robust aus der JSON-Antwort – das Panel liefert String-IDs
/// (z. B. '0123456789abcdef01234567'), Zahlen kommen seltener vor.
func serverSid(from s: [String: Any]) -> String? {
    switch s["id"] {
    case let str as String:
        let t = str.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : t
    case let n as NSNumber:
        return n.stringValue
    case let i as Int:
        return String(i)
    default:
        return nil
    }
}

/// Server-Meta-Zeile „Game · Plan · von X“ wie in den Listen.
func serverMeta(_ s: [String: Any]) -> String {
    var parts: [String] = []
    if let game = s["game"] as? String, !game.isEmpty { parts.append(game) }
    if let plan = s["plan"] as? String, !plan.isEmpty { parts.append(plan) }
    if let owner = s["owner_name"] as? String, !owner.isEmpty { parts.append("von \(owner)") }
    return parts.joined(separator: " · ")
}

// ── Schrift, die mit der Systemschriftgröße wächst ─────────────────────────
// `.font(.system(size:))` bleibt immer gleich groß. `scaledFont` nimmt dieselbe
// Grundgröße und skaliert sie wie die Textstile von iOS (Einstellungen →
// Anzeige & Helligkeit → Textgröße, inkl. größere Textgrößen).
struct ScaledFont: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize
    let size: CGFloat
    var weight: Font.Weight = .regular
    var design: Font.Design = .default

    func body(content: Content) -> some View {
        content.font(.system(size: scaled, weight: weight, design: design))
    }

    /// Grundgröße × Faktor der eingestellten Textgröße (liest die Umgebung, damit
    /// eine Änderung der Textgröße sofort neu zeichnet)
    private var scaled: CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: Self.category(typeSize))
        return UIFontMetrics(forTextStyle: .body).scaledValue(for: size, compatibleWith: traits)
    }

    private static func category(_ t: DynamicTypeSize) -> UIContentSizeCategory {
        switch t {
        case .xSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .xLarge: return .extraLarge
        case .xxLarge: return .extraExtraLarge
        case .xxxLarge: return .extraExtraExtraLarge
        case .accessibility1: return .accessibilityMedium
        case .accessibility2: return .accessibilityLarge
        case .accessibility3: return .accessibilityExtraLarge
        case .accessibility4: return .accessibilityExtraExtraLarge
        case .accessibility5: return .accessibilityExtraExtraExtraLarge
        @unknown default: return .large
        }
    }
}

extension View {
    func scaledFont(_ size: CGFloat, weight: Font.Weight = .regular,
                    design: Font.Design = .default) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design))
    }
}
