import SwiftUI
import WebKit

/// A sheet that loads cursor.com/dashboard/usage inside the app's WKWebView
/// (same persistent data store the scraper uses). Sign in once here and the
/// Cursor card will populate on the next Refresh.
struct CursorSignInView: View {
    @Environment(\.dismiss) var dismiss
    var onSignedIn: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            CursorWebView(onSignedIn: {
                onSignedIn()
                dismiss()
            })
        }
        .frame(width: 860, height: 640)
    }

    private var toolbar: some View {
        HStack {
            Text("Sign in to Cursor")
                .font(.headline)
            Spacer()
            Text("Close once you can see your usage table")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Done") { dismiss() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

// MARK: - WKWebView wrapper

struct CursorWebView: NSViewRepresentable {
    var onSignedIn: () -> Void

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()   // same store the scraper uses
        let wv = WKWebView(frame: .zero, configuration: config)
        wv.navigationDelegate = context.coordinator
        wv.load(URLRequest(url: URL(string: "https://cursor.com/dashboard/usage")!))
        return wv
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onSignedIn: onSignedIn) }

    final class Coordinator: NSObject, WKNavigationDelegate {
        let onSignedIn: () -> Void
        init(onSignedIn: @escaping () -> Void) { self.onSignedIn = onSignedIn }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            // If we land on the usage page (not the login page), user is signed in
            if webView.url?.absoluteString.contains("dashboard/usage") == true {
                onSignedIn()
            }
        }
    }
}
