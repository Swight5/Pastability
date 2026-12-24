import Foundation
import PastabilityCore

@main
struct PastabilitySelfTest {
    static func assertCheck(_ condition: Bool, _ message: String) {
        if !condition {
            fputs("FAIL: \(message)\n", stderr)
            exit(1)
        }
        print("PASS: \(message)")
    }

    static func main() throws {
        // 1. Classifier
        let colorClip = ClipClassifier.classifyText("#2473D8")
        assertCheck(colorClip.kind == .color, "Classifies hex color")
        assertCheck(colorClip.parsedColor?.hexString == "#2473D8", "Formats hex color")
        assertCheck(colorClip.parsedColor?.rgbString == "rgb(36, 115, 216)", "Formats RGB color")

        let linkClip = ClipClassifier.classifyText("https://example.com/docs/intro?utm_source=twitter&id=42")
        assertCheck(linkClip.kind == .link, "Classifies HTTP/HTTPS URL")

        let swiftClip = ClipClassifier.classifyText("import SwiftUI\nfunc hello(name: String) -> String { return name }")
        assertCheck(swiftClip.kind == .code && swiftClip.codeLanguage == "Swift", "Detects Swift code")

        let jsonClip = ClipClassifier.classifyText("{\"app\":\"Pastability\",\"local\":true}")
        assertCheck(jsonClip.kind == .code && jsonClip.codeLanguage == "JSON", "Detects JSON code")

        // 2. Smart Paste URL tracking strip
        let dirty = "https://pastability.dev/release?id=99&utm_source=newsletter&fbclid=abc123&gclid=xyz"
        let clean = SmartPasteEngine.apply(.stripURLTracking, to: dirty)
        assertCheck(clean == "https://pastability.dev/release?id=99", "Strips tracking params while keeping real params")

        // 3. Smart Paste PDF line break cleanup
        let pdf = "Pastability keeps your clip-\nboard history private\nand searchable.\n\nSecond para-\ngraph here."
        let cleanedPDF = SmartPasteEngine.apply(.cleanPDFBreaks, to: pdf)
        assertCheck(
            cleanedPDF == "Pastability keeps your clipboard history private and searchable.\n\nSecond paragraph here.",
            "Cleans PDF hyphenated line breaks"
        )

        // 4. Case & JSON transforms
        assertCheck(SmartPasteEngine.apply(.camelCase, to: "notch_shelf_controller") == "notchShelfController", "Converts to camelCase")
        assertCheck(SmartPasteEngine.apply(.snakeCase, to: "NotchShelfController") == "notch_shelf_controller", "Converts to snake_case")
        assertCheck(SmartPasteEngine.apply(.kebabCase, to: "Smart Paste Engine") == "smart-paste-engine", "Converts to kebab-case")
        let pretty = SmartPasteEngine.apply(.prettyJSON, to: "{\"b\":2,\"a\":1}")
        assertCheck(pretty.contains("\n") && pretty.contains("\"a\" : 1"), "Pretty-prints JSON")

        // 5. Semantic & typo-tolerant search
        let boardingPass = ClipItem(
            kind: .screenshot,
            title: "Delta Boarding Pass Gate B14",
            ocrText: "Seat 12A Departure SFO to JFK Confirmation PNR 8XK2"
        )
        let invoice = ClipItem(
            kind: .text,
            title: "December Receipt",
            textContent: "Stripe billing payment subtotal $49.00 USD"
        )
        let items = [boardingPass, invoice]

        let flightHits = SemanticSearchEngine.search(query: "flight", in: items)
        assertCheck(flightHits.first?.item.id == boardingPass.id && flightHits.first?.matchedSemantically == true, "Semantic search recalls boarding pass for 'flight'")

        let typoHits = SemanticSearchEngine.search(query: "recipt", in: items)
        assertCheck(typoHits.first?.item.id == invoice.id, "Typo-tolerant search recalls 'Receipt' for 'recipt'")
        assertCheck(!typoHits.first!.highlightedTerms.isEmpty, "Returns highlighted keyword terms")

        // 5b. Operator search, date range & sort order
        let oldClip = ClipItem(
            createdAt: Date().addingTimeInterval(-45 * 86_400),
            kind: .link,
            title: "Old Safari Research",
            textContent: "https://example.org/archive",
            sourceAppName: "Safari",
            tags: ["Research"],
            pasteCount: 9
        )
        let combined = [boardingPass, invoice, oldClip]
        let opHits = SemanticSearchEngine.search(query: "app:safari tag:research", in: combined)
        assertCheck(opHits.count == 1 && opHits.first?.item.id == oldClip.id, "Supports app: and tag: search operators")

        let olderOnly = SemanticSearchEngine.search(query: "", in: combined, dateRange: .older)
        assertCheck(olderOnly.count == 1 && olderOnly.first?.item.id == oldClip.id, "Filters Archive (>30d) date range accurately")

        let mostUsed = SemanticSearchEngine.search(query: "", in: combined, sortOrder: .mostUsed)
        assertCheck(mostUsed.first?.item.id == oldClip.id, "Sorts by Most Reused count accurately")

        // 5c. Commercial transforms: Secret redaction, JWT decode, CSV->MD, Unix Epoch, Snippets
        let secret = "Authorization: Bearer sk_live_1234567890abcdefghij"
        assertCheck(SensitiveDataDetector.containsSensitiveSecret(secret), "Detects sensitive API keys")
        let masked = SmartPasteEngine.apply(.redactSecrets, to: secret)
        assertCheck(masked.contains("••••••") && !masked.contains("1234567890"), "Redacts API keys cleanly")

        let csv = "Name,Role\nAlex,Designer\nSam,Engineer"
        let md = SmartPasteEngine.apply(.csvToMarkdownTable, to: csv)
        assertCheck(md.contains("| Name | Role |") && md.contains("| --- | --- |"), "Converts CSV to Markdown table")

        assertCheck(SmartPasteEngine.isUnixTimestamp("1766491200"), "Detects Unix epoch timestamp")
        let decodedDate = SmartPasteEngine.apply(.unixTimestampToDate, to: "1766491200")
        assertCheck(decodedDate.contains("2025") || decodedDate.contains("2026"), "Formats Unix timestamp into readable date")

        let snippet = SnippetItem(title: "Wrap", body: "```\n{{clipboard}}\n``` ({{iso_date}})")
        let expanded = snippet.expanded(clipboard: "print(1)")
        assertCheck(expanded.contains("print(1)") && !expanded.contains("{{iso_date}}"), "Expands dynamic snippet variables")

        // 5d. Workspace filtering
        let devWS = WorkspaceItem(name: "Dev", accentHex: "#E87E24", symbolName: "terminal.fill")
        let wsClip = ClipItem(kind: .code, title: "Build Script", textContent: "swift build", workspaceID: devWS.id)
        let wsMatches = SemanticSearchEngine.search(query: "", in: [boardingPass, wsClip], workspaceID: devWS.id)
        assertCheck(wsMatches.count == 1 && wsMatches.first?.item.id == wsClip.id, "Filters clips cleanly by Workspace")

        // 6. Vault persistence & backup
        let tmpRoot = FileManager.default.temporaryDirectory.appendingPathComponent("pastability-test-\(UUID().uuidString)", isDirectory: true)
        let tmpBackup = tmpRoot.appendingPathComponent("Backups", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpRoot) }

        let store = LocalVaultStore(baseDirectory: tmpRoot, backupDirectory: tmpBackup)
        let sample = ClipClassifier.classifyText("Hello local vault")
        try store.saveClips([sample])
        let reloaded = store.loadClips()
        assertCheck(reloaded.count == 1 && reloaded.first?.textContent == "Hello local vault", "Persists and reloads local vault")

        let backupURL = try store.writeBackup(items: reloaded)
        assertCheck(FileManager.default.fileExists(atPath: backupURL.path), "Writes Documents backup JSON")

        print("ALL PASTABILITY CORE CHECKS PASSED.")
    }
}
