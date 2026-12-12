// SPDX-License-Identifier: GPL-3.0-only
//
//  FacetLog.swift
//  App-wide, timestamped session log — same shape as GestaltX's:
//  "[HH:mm:ss] [tag] message" plain lines, monospaced text, share + clear.
//

import SwiftUI
import UIKit

@MainActor
final class FacetLog: ObservableObject {
    static let shared = FacetLog()

    @Published private(set) var lines: [String] = []
    private let capacity = 1200
    private var observer: NSObjectProtocol?

    private init() {
        // The hotd0g access layer forwards every step over this notification
        // (connected / bootstrap / carrier / grant / lease …), so the session
        // log reads like GestaltX's [worse_query] lines.
        observer = NotificationCenter.default.addObserver(
            forName: Notification.Name("CardFace.access.log"),
            object: nil,
            queue: nil
        ) { note in
            guard let message = note.userInfo?["message"] as? String else { return }
            FacetLog.shared.append("[hotd0g] \(message)")
        }
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    /// Append one line from any thread.
    nonisolated func append(_ text: String) {
        let line = "[\(Self.formatter.string(from: .now))] \(text)"
        Task { @MainActor in
            self.lines.append(line)
            if self.lines.count > self.capacity {
                self.lines.removeFirst(self.lines.count - self.capacity)
            }
        }
    }

    func clear() { lines.removeAll() }

    var text: String { lines.joined(separator: "\n") + (lines.isEmpty ? "" : "\n") }
}

struct ShareSheet: UIViewControllerRepresentable {
    let export: TemporaryExport
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [export.url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in export.cleanUp() }
        return controller
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct LogView: View {
    @ObservedObject private var log = FacetLog.shared
    @State private var export: TemporaryExport?

    private func shareLog() {
        guard !log.lines.isEmpty else { return }
        let name = "Facet-session-\(Int(Date.now.timeIntervalSince1970)).log"
        export = try? TemporaryExport(data: Data(log.text.utf8), name: name)
    }

    var body: some View {
        ScrollView {
            Text(log.lines.isEmpty ? L("No activity yet.") : log.text)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .environment(\.layoutDirection, .leftToRight)
        }
        .navigationTitle(L("Session Log"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { shareLog() } label: { Image(systemName: "square.and.arrow.up") }
                    .disabled(log.lines.isEmpty)
                    .accessibilityLabel(L("Share Log"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Clear")) { log.clear() }
                    .disabled(log.lines.isEmpty)
            }
        }
        .sheet(item: $export) { ShareSheet(export: $0) }
    }
}
