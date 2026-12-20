import SwiftUI
import UIKit

/// Live-Konsole – Ausgabe, Statuszeile und Befehlskomposition wie
/// `consoleScreen()` der Flutter-App.
struct ConsoleView: View {
    let serverId: Int
    @EnvironmentObject var session: Session

    @State private var lines: [(text: String, muted: Bool)] = []
    @State private var status = "Verbinde …"
    @State private var input = ""
    @State private var socket: ConsoleSocket?
    @State private var stick = true
    @FocusState private var inputFocused: Bool

    private static let ansi = try! NSRegularExpression(pattern: #"\x1b\[[0-9;]*m"#)

    var body: some View {
        VStack(spacing: 0) {
            // Statuszeile
            HStack(spacing: 8) {
                Circle()
                    .fill(status == "Live verbunden" ? Brand.success : Brand.muted)
                    .frame(width: 10, height: 10)
                Text(status)
                    .font(.caption)
                    .foregroundStyle(Brand.muted)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            // Ausgabe
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { idx, line in
                            Text(line.text)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(line.muted ? Brand.muted : Color(hex: 0xFFD7DEEA))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(idx)
                        }
                    }
                    .padding(12)
                }
                .background(Color(hex: 0xFF070B16))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 16)
                .onTapGesture { stick.toggle() }
                .onChange(of: lines.count) { _ in
                    if stick, let last = lines.indices.last {
                        proxy.scrollTo(last, anchor: .bottom)
                    }
                }
            }

            // Eingabe
            HStack(spacing: 10) {
                TextField("Befehl, z. B. say Hallo", text: $input)
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .focused($inputFocused)
                    .onSubmit { Task { await send() } }
                Button {
                    Task { await send() }
                } label: {
                    Image(systemName: "paperplane.fill")
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.borderedProminent)
                .tint(Brand.accent)
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .navigationTitle("Konsole")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if socket == nil { connect() }
        }
        .onDisappear {
            socket?.close()
            socket = nil
        }
        .onChange(of: input) { newValue in
            if newValue.count > 500 {
                input = String(newValue.prefix(500))
            }
        }
    }

    private func connect() {
        let s = ConsoleSocket(api: session.api, serverId: String(serverId))
        s.onConnected = { lines = [] }
        s.onStatusText = { status = $0 }
        s.onOutput = { add($0, muted: false) }
        s.onStatusKey = { add("[\(serverStateLabel($0))]", muted: true) }
        s.onDaemonMessage = { add("[\($0)]", muted: true) }
        socket = s
        Task { await s.connect() }
    }

    private func add(_ txt: String, muted: Bool) {
        // ANSI-Bereinigung + \r entfernen wie in der Flutter-App.
        let range = NSRange(txt.startIndex..., in: txt)
        let cleaned = ConsoleView.ansi
            .stringByReplacingMatches(in: txt, range: range, withTemplate: "")
            .replacingOccurrences(of: "\r", with: "")
        lines.append((text: cleaned, muted: muted))
        while lines.count > 1000 { lines.removeFirst() }
    }

    private func send() async {
        let v = input.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty, let socket else { return }
        do {
            let echo = try await socket.sendCommand(v)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            input = ""
            if echo { add("> \(v)", muted: true) }
        } catch let e as ApiError {
            ToastCenter.shared.show(e.message, error: true)
        } catch {
            ToastCenter.shared.show("Etwas ist schiefgelaufen.", error: true)
        }
    }
}
