import SwiftUI
import UIKit

// ── Formular-Sheet (Select- & Checkbox-Felder wie `askDialog`) ──────────────
// UIAlertController-Alerts können keine Picker/Checks zeigen – daher ein
// SwiftUI-Sheet, das dieselbe Vertragssignatur hat: Werte rein, API-Call
// kommt vom Caller, Fehler erscheinen im Sheet (Retry-Schleife wie Flutter).

enum SheetFieldKind {
    case text, password, email, number, select, checks
}

struct SheetField: Identifiable {
    let name: String
    let label: String
    var kind: SheetFieldKind = .text
    var value: String = ""
    var options: [String: String] = [:]   // Wert -> Anzeige (select/checks)
    var checked: [String] = []            // checks: vorselektiert
    var id: String { name }
}

@MainActor
final class FormSheetState: ObservableObject {
    let title: String
    let text: String
    let fields: [SheetField]
    let button: String
    let danger: Bool
    let submit: ([String: Any]) async -> String?
    let onDone: ([String: Any]?) -> Void

    @Published var values: [String: String] = [:]
    @Published var checks: [String: Set<String>] = [:]
    @Published var error: String?
    @Published var busy = false

    init(title: String, text: String, fields: [SheetField], button: String,
         danger: Bool,
         submit: @escaping ([String: Any]) async -> String?,
         onDone: @escaping ([String: Any]?) -> Void) {
        self.title = title
        self.text = text
        self.fields = fields
        self.button = button
        self.danger = danger
        self.submit = submit
        self.onDone = onDone
        for f in fields {
            values[f.name] = f.value
            checks[f.name] = Set(f.checked)
        }
    }

    func run() {
        guard !busy else { return }
        busy = true
        error = nil
        Task { @MainActor in
            var payload: [String: Any] = [:]
            for f in fields {
                switch f.kind {
                case .checks:
                    payload[f.name] = Array(checks[f.name] ?? [])
                default:
                    payload[f.name] = values[f.name] ?? ""
                }
            }
            if let msg = await submit(payload) {
                error = msg
                busy = false
            } else {
                busy = false
                onDone(payload)
            }
        }
    }
}

struct FormSheetView: View {
    @ObservedObject var state: FormSheetState

    var body: some View {
        NavigationView {
            Form {
                if !state.text.isEmpty {
                    Section {
                        Text(state.text)
                            .font(.subheadline)
                            .foregroundStyle(Brand.muted)
                    }
                }
                ForEach(state.fields) { f in
                    field(f)
                }
                if let error = state.error {
                    Section {
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(Brand.error)
                    }
                }
            }
            .navigationTitle(state.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") {
                        state.onDone(nil)
                    }
                    .disabled(state.busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if state.busy {
                        ProgressView()
                    } else {
                        Button(state.button) { state.run() }
                            .fontWeight(.semibold)
                            .tint(state.danger ? Brand.error : Brand.accent)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func field(_ f: SheetField) -> some View {
        switch f.kind {
        case .select:
            Picker(f.label, selection: Binding(
                get: { state.values[f.name] ?? f.value },
                set: { state.values[f.name] = $0 }
            )) {
                ForEach(Array(f.options.keys.sorted()), id: \.self) { key in
                    Text(f.options[key] ?? key).tag(key)
                }
            }
        case .checks:
            Section(f.label) {
                ForEach(Array(f.options.keys.sorted()), id: \.self) { key in
                    Toggle(f.options[key] ?? key, isOn: Binding(
                        get: { state.checks[f.name]?.contains(key) ?? false },
                        set: { on in
                            var set = state.checks[f.name] ?? []
                            if on { set.insert(key) } else { set.remove(key) }
                            state.checks[f.name] = set
                        }
                    ))
                }
            }
        case .password:
            SecureField(f.label, text: binding(f))
                .textContentType(.password)
        case .email:
            TextField(f.label, text: binding(f))
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        case .number:
            TextField(f.label, text: binding(f))
                .keyboardType(.numberPad)
        case .text:
            TextField(f.label, text: binding(f))
                .autocorrectionDisabled()
        }
    }

    private func binding(_ f: SheetField) -> Binding<String> {
        Binding(get: { state.values[f.name] ?? "" },
                set: { state.values[f.name] = $0 })
    }
}

/// `askDialog` mit Select-/Checkbox-Support. Liefert die Werte bei OK,
/// nil beim Abbrechen; API-Fehler bleiben im Sheet (erneuter Versuch).
@MainActor
func formSheet(title: String, text: String = "", fields: [SheetField],
               button: String = "OK", danger: Bool = false,
               submit: @escaping ([String: Any]) async -> String?
        ) async -> [String: Any]? {
    await withCheckedContinuation { cont in
        let state = FormSheetState(
            title: title, text: text, fields: fields, button: button,
            danger: danger, submit: submit,
            onDone: { values in
                topViewController()?.dismiss(animated: true) {
                    cont.resume(returning: values)
                }
            }
        )
        let host = UIHostingController(rootView: FormSheetView(state: state))
        host.modalPresentationStyle = .pageSheet
        topViewController()?.present(host, animated: true)
    }
}

/// Aktionen-Sheet wie `showActionsSheet` (Titel, Untertitel, Aktionen).
/// Rückgabe = Index der gewählten Aktion, nil = abgebrochen.
@MainActor
func actionsSheet(title: String, subtitle: String? = nil,
                  actions: [(label: String, danger: Bool)])
        async -> Int? {
    await withCheckedContinuation { cont in
        let alert = UIAlertController(title: title, message: subtitle,
                                      preferredStyle: .actionSheet)
        for (i, a) in actions.enumerated() {
            alert.addAction(UIAlertAction(
                title: a.label,
                style: a.danger ? .destructive : .default) { _ in
                cont.resume(returning: i)
            })
        }
        alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in
            cont.resume(returning: nil)
        })
        topViewController()?.present(alert, animated: true)
    }
}

// ── Datum wie `fmtDate()` der Alt-App (de-AT, `18.12.2026, 14:30`) ──────────

func fmtDate(_ iso: String) -> String {
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "de_AT")
    fmt.dateFormat = "dd.MM.yyyy, HH:mm"
    fmt.timeZone = .current
    let parser = ISO8601DateFormatter()
    parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    var date = parser.date(from: iso)
    if date == nil {
        parser.formatOptions = [.withInternetDateTime]
        date = parser.date(from: iso)
    }
    if date == nil {
        let plain = DateFormatter()
        plain.dateFormat = "yyyy-MM-dd HH:mm:ss"
        date = plain.date(from: iso)
    }
    guard let date else { return "" }
    return fmt.string(from: date)
}
