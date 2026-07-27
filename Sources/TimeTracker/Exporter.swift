import AppKit
import Foundation
import TimeCore
import WebKit

@MainActor
final class PDFRenderer: NSObject, WKNavigationDelegate {
    private var webView: WKWebView?
    private var loadContinuation: CheckedContinuation<Void, Error>?

    func render(html: String) async throws -> Data {
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 850, height: 1100))
        webView.navigationDelegate = self
        self.webView = webView   // keep alive during load
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            loadContinuation = c
            webView.loadHTMLString(html, baseURL: nil)
        }
        let data = try await webView.pdf(configuration: WKPDFConfiguration())
        self.webView = nil
        return data
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadContinuation?.resume()
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!,
                 withError error: Error) {
        loadContinuation?.resume(throwing: error)
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                 withError error: Error) {
        loadContinuation?.resume(throwing: error)
        loadContinuation = nil
    }
}

enum Exporter {
    /// Writes FareAudit-Time-<month>.csv and .pdf into the data directory,
    /// overwriting any previous export for that month (per spec).
    @MainActor
    static func exportMonth(_ month: String, state: AppState) async throws -> [URL] {
        let rollup = Rollups.rollup(month: month, entries: state.entries)
        let directory = state.store.directory
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)

        let html = ReportHTML.html(for: rollup, config: state.config)
        let pdfData = try await PDFRenderer().render(html: html)

        let csvURL = directory.appendingPathComponent("FareAudit-Time-\(month).csv")
        try Data(CSVExport.csv(for: rollup).utf8).write(to: csvURL, options: .atomic)

        let pdfURL = directory.appendingPathComponent("FareAudit-Time-\(month).pdf")
        try pdfData.write(to: pdfURL, options: .atomic)

        return [csvURL, pdfURL]
    }

    @MainActor
    static func exportAndReveal(_ month: String, state: AppState) {
        Task {
            do {
                let urls = try await exportMonth(month, state: state)
                NSWorkspace.shared.activateFileViewerSelecting(urls)
            } catch {
                let alert = NSAlert()
                alert.messageText = "Export failed"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }
}
