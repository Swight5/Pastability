import CryptoKit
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

        // 7. Restore: adds what is missing, never duplicates, drops images that no longer exist
        let lostImage = ClipItem(kind: .image, title: "Lost", imageFileName: "missing.png", contentHash: "lost")
        let readableImage = ClipItem(kind: .image, title: "Readable", ocrText: "Gate B14", imageFileName: "missing2.png", contentHash: "readable")
        let otherClip = ClipClassifier.classifyText("Only in the backup")
        let payload = try store.readBackup(at: store.writeBackup(items: [sample, otherClip, lostImage, readableImage]))
        let restored = store.clipsToRestore(from: payload, existing: [sample])
        assertCheck(restored.map(\.title) == ["Only in the backup", "Readable"], "Restores only missing, usable clips")
        assertCheck(restored.last?.imageFileName == nil, "Drops references to image files that are gone")
        assertCheck(store.clipsToRestore(from: payload, existing: [sample] + restored).isEmpty, "Restoring twice adds nothing")

        // 8. Settings from older versions skip the welcome window
        assertCheck(!store.loadSettings().hasSeenWelcome, "New installs see the welcome window")
        try Data("{\"maxHistoryCount\":1000}".utf8).write(to: store.settingsFileURL)
        assertCheck(store.loadSettings().hasSeenWelcome, "Existing users skip the welcome window")

        // 9. Licensing
        let signingKey = Curve25519.Signing.PrivateKey()
        let publicKey = signingKey.publicKey.rawRepresentation.base64EncodedString()
        let license = License(licensee: "Ada Lovelace", issuedAt: Date(timeIntervalSince1970: 1_766_491_200))
        let key = try LicenseCodec.issue(license, signedWith: signingKey)
        assertCheck(try LicenseCodec.verify(key, publicKeyBase64: publicKey) == license, "Verifies a genuine license")
        let wrapped = "  " + key.prefix(40) + "\n" + key.dropFirst(40) + "\n"
        assertCheck((try? LicenseCodec.verify(wrapped, publicKeyBase64: publicKey)) == license, "Accepts a key wrapped by an email client")

        let forged = try LicenseCodec.issue(license, signedWith: Curve25519.Signing.PrivateKey())
        assertCheck(licenseError(forged, publicKey) == .badSignature, "Rejects a license signed by someone else")
        let otherPayload = try LicenseCodec.issue(License(licensee: "Mallory"), signedWith: signingKey).split(separator: ".")[1]
        let parts = key.split(separator: ".")
        assertCheck(licenseError("\(parts[0]).\(otherPayload).\(parts[2])", publicKey) == .badSignature, "Rejects an edited license")
        assertCheck(licenseError("hello", publicKey) == .malformed, "Rejects text that is not a license")

        let start = Date(timeIntervalSince1970: 1_766_491_200)
        func status(day: Double, key: String? = nil, publicKey: String? = publicKey) -> PlanStatus {
            .evaluate(
                record: LicenseRecord(trialStartedAt: start, licenseKey: key),
                publicKeyBase64: publicKey,
                now: start.addingTimeInterval(day * 86_400)
            )
        }
        assertCheck(status(day: 0) == .trial(daysLeft: 14), "Trial starts with 14 days")
        assertCheck(status(day: 13.9) == .trial(daysLeft: 1), "Trial still runs on the last day")
        assertCheck(status(day: 14) == .free, "Trial ends after 14 days")
        assertCheck(status(day: -30) == .trial(daysLeft: 14), "Moving the clock back never extends the trial past 14 days")
        assertCheck(status(day: 99, key: key) == .pro(license), "A license outlives the trial")
        assertCheck(status(day: 99, key: forged) == .free, "A forged license does not unlock Pro")
        assertCheck(status(day: 99, publicKey: nil) == .unrestricted, "Builds without a public key lock nothing")
        assertCheck(!PlanStatus.free.hasPro && PlanStatus.trial(daysLeft: 1).hasPro, "Trial includes Pro, Free does not")

        // 10. Insights
        let day: TimeInterval = 86_400
        let noon = Calendar.current.startOfDay(for: Date()).addingTimeInterval(day / 2)
        let summary = InsightsSummary(items: [
            ClipItem(createdAt: noon, kind: .text, title: "a", textContent: "a", sourceAppName: "Safari", pasteCount: 3),
            ClipItem(createdAt: noon, kind: .text, title: "b", textContent: "b", sourceAppName: "Safari"),
            ClipItem(createdAt: noon.addingTimeInterval(-day), kind: .text, title: "c", textContent: "c", sourceAppName: "Mail", pasteCount: 5),
            ClipItem(createdAt: noon.addingTimeInterval(-40 * day), kind: .text, title: "d", textContent: "d")
        ], now: noon)
        assertCheck(summary.days.count == 14 && summary.days.suffix(2).map(\.count) == [1, 2], "Counts clips per day, oldest first")
        assertCheck(summary.pasteCount == 8 && summary.reusedClipCount == 2, "Totals pastes and reused clips")
        assertCheck(summary.topSources.map(\.name) == ["Safari", "Mail"], "Ranks source apps")
        assertCheck(summary.mostReused.map(\.title) == ["c", "a"], "Ranks most reused clips")

        print("ALL PASTABILITY CORE CHECKS PASSED.")
    }

    static func licenseError(_ key: String, _ publicKey: String) -> LicenseError? {
        do {
            _ = try LicenseCodec.verify(key, publicKeyBase64: publicKey)
            return nil
        } catch {
            return error as? LicenseError
        }
    }
}
