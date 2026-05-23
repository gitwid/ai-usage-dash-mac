import Foundation
import WebKit

@MainActor
final class CursorService: NSObject {
    private var webView: WKWebView?

    func fetchSummary() async -> CursorSummary {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: config)
        self.webView = wv
        defer { self.webView = nil }

        guard let url = URL(string: "https://cursor.com/dashboard/usage") else {
            return failed("Bad URL")
        }

        wv.load(URLRequest(url: url))

        // Wait for initial navigation (max 20s)
        let navDeadline = Date().addingTimeInterval(20)
        while wv.isLoading && Date() < navDeadline {
            try? await Task.sleep(nanoseconds: 300_000_000)
        }

        guard wv.url?.absoluteString.contains("cursor.com/dashboard") == true else {
            return failed("Sign in required — tap ⚙️ → Sign in to Cursor")
        }

        // Simple synchronous JS — no Promises, no disallowed types.
        // Retry up to 10× (×1.5s) waiting for React to render the table.
        // cursor.com uses div-based ARIA table (no <tbody>/<tr>/<td>)
        // Rows: div[role="row"].dashboard-table-row
        // Cells: div[role="cell"] inside each row
        let js = """
        (function() {
            var rows = document.querySelectorAll('div.dashboard-table-row[role="row"]');
            if (rows.length === 0) { return null; }
            var out = [];
            for (var i = 0; i < rows.length; i++) {
                var cells = rows[i].querySelectorAll('div[role="cell"]');
                if (cells.length >= 4) {
                    out.push(
                        (cells[1] ? cells[1].innerText.trim() : '') + '|' +
                        (cells[3] ? cells[3].innerText.trim() : '0')
                    );
                }
            }
            return out.join('\\n');
        })();
        """

        for _ in 0..<10 {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if let raw = try? await wv.evaluateJavaScript(js),
               let text = raw as? String, !text.isEmpty {
                return parse(text)
            }
        }

        return failed("No data found — make sure you're signed in to Cursor")
    }

    // MARK: - Parse pipe-delimited rows

    private func parse(_ text: String) -> CursorSummary {
        var included = 0.0
        var onDemand = 0.0

        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "|", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let type   = String(parts[0])
            let tokens = parseTokens(String(parts[1]))
            if type.lowercased().contains("included") {
                included += tokens
            } else {
                onDemand += tokens
            }
        }

        return CursorSummary(
            includedTokens: included,
            onDemandTokens: onDemand,
            lastUpdated: Date(),
            error: nil
        )
    }

    /// "1.5m" → 1_500_000  |  "626.9k" → 626_900  |  "3m" → 3_000_000
    private func parseTokens(_ raw: String) -> Double {
        let s = raw.lowercased().trimmingCharacters(in: .whitespaces)
        if s.hasSuffix("m"), let n = Double(s.dropLast()) { return n * 1_000_000 }
        if s.hasSuffix("k"), let n = Double(s.dropLast()) { return n * 1_000 }
        return Double(s) ?? 0
    }

    private func failed(_ msg: String) -> CursorSummary {
        CursorSummary(includedTokens: 0, onDemandTokens: 0, lastUpdated: nil, error: msg)
    }
}
