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
    /// Writes <displayName>-Time-<month>.csv and .pdf into the client's folder,
    /// overwriting any previous export for that month (per spec).
    @MainActor
    static func exportMonth(_ month: String, client: Client) async throws -> [URL] {
        // A client with a load error has empty entries; exporting would overwrite good files.
        guard client.canWrite, let config = client.config else {
            throw TrackerError.clientUnavailable(
                "\(client.displayName): \(client.error ?? "config.json is missing.")")
        }
        let rollup = Rollups.rollup(month: month, entries: client.entries)
        let directory = URL(fileURLWithPath: client.path)
        try FileManager.default.createDirectory(at: directory,
                                                withIntermediateDirectories: true)
        let prefix = client.displayName.replacingOccurrences(of: "/", with: "-") + "-Time-"

        let html = ReportHTML.html(for: rollup, config: config)
        let pdfData = try await PDFRenderer().render(html: html)

        let csvURL = directory.appendingPathComponent("\(prefix)\(month).csv")
        try Data(CSVExport.csv(for: rollup).utf8).write(to: csvURL, options: .atomic)

        let pdfURL = directory.appendingPathComponent("\(prefix)\(month).pdf")
        try pdfData.write(to: pdfURL, options: .atomic)

        return [csvURL, pdfURL]
    }

    @MainActor
    static func exportAndReveal(_ month: String, client: Client) {
        Task {
            do {
                let urls = try await exportMonth(month, client: client)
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
