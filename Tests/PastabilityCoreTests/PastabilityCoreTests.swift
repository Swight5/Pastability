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

        // 11. The color wall
        assertCheck(ColorAtlas.count == 5400 && Set(ColorAtlas.codes).count == 5400, "The wall has 5,400 different colors")
        assertCheck(ColorAtlas.rows == 75 && ColorAtlas.rooms.last?.rows.upperBound == 75, "The rooms fill the whole wall")
        assertCheck(ColorAtlas.serial(7) == "PB-0007" && ColorAtlas.color(5400)?.hexString == "#C9372C", "Serials follow the wall, and the logo's red closes it")
        assertCheck(ColorAtlas.color(0) == nil && ColorAtlas.color(5401) == nil && ColorAtlas.color(column: 72, row: 0) == nil, "Nothing outside the wall")
        assertCheck((1...5400).allSatisfy { ColorAtlas.nearest(to: ColorAtlas.color($0)!.color).number == $0 }, "Every color finds itself")
        let orange = ParsedColor(hex: "#E87E24")!
        assertCheck(ColorAtlas.nearest(to: orange).name == "Pastability Orange", "The logo's orange is on the wall")
        assertCheck(ColorAtlas.hueName(orange.oklch.hue) == "Orange" && ColorAtlas.hueName(359) == "Rose", "Names hues")
        assertCheck((1...5400).allSatisfy { !ColorAtlas.name(of: $0).isEmpty }, "Every color has a name")
        assertCheck(ColorAtlas.matches(for: "PB-0427") == [427] && ColorAtlas.matches(for: "427") == [427], "Finds a serial")
        assertCheck(ColorAtlas.matches(for: "e87e24") == [ColorAtlas.nearest(to: orange).number] && ColorAtlas.matches(for: "  ") == nil, "Finds the closest match to a code")
        let teals = ColorAtlas.matches(for: "dusty teal")!
        assertCheck(teals.count == 42 && teals.allSatisfy { ColorAtlas.name(of: $0).hasSuffix("Dusty Teal") }, "Finds colors by words (\(teals.count))")
        assertCheck(ColorAtlas.matches(for: "tomato")?.count == 1 && ColorAtlas.matches(for: "zzz") == [], "Finds named colors")

        for hex in ["#E87E24", "#2473D8", "#000000", "#FFFFFF", "#7FFF00", "#123456"] {
            assertCheck(ParsedColor(hex: hex)!.oklch.color.hexString == hex, "\(hex) survives the trip through OKLCH")
        }
        assertCheck(orange.oklchString == "oklch(69.9% 0.161 54.7)", "Writes OKLCH the way CSS reads it: \(orange.oklchString)")
        let paper = ParsedColor(hex: "#F6F3EC")!, black = ParsedColor(hex: "#000")!
        assertCheck(orange.contrast(with: paper) < 4.5 && orange.readable(on: paper).contrast(with: paper) >= 4.5, "Darkens a color until it reads on paper")
        assertCheck(ParsedColor(hex: "#202060")!.readable(on: black).contrast(with: black) >= 4.5, "Lightens a color until it reads on black")

        // 12. Your own colors
        var mine = ColorCollection()
        let first = mine.add(hex: "#E87E24", name: "Hot", origin: .screen, sourceAppName: "Safari")
        let second = mine.add(hex: "#2473D8", name: "Cool", note: "for buttons", origin: .mixed)
        assertCheck(first.serial == "MY-0001" && second.serial == "MY-0002" && mine.pins.first?.id == second.id, "Pins get serials, newest first")
        mine.remove(second.id)
        assertCheck(mine.add(hex: "#111111", name: "Third", origin: .wall).serial == "MY-0003", "A serial is never given out twice")
        mine.restore(second, at: 1)
        assertCheck(mine.pins.map(\.number) == [3, 2, 1] && mine.matching("safari").count == 1 && mine.matching("my-0002").count == 1, "Restores and finds pins")
        try store.saveColors(mine)
        assertCheck(store.loadColors().pins.map(\.serial) == mine.pins.map(\.serial) && store.loadColors().nextNumber == 4, "Keeps your colors on disk")
        var other = ColorCollection()
        other.add(hex: "#ABCDEF", name: "Elsewhere", origin: .mixed)
        var merged = mine
        assertCheck(merged.merge(other) == 1 && merged.merge(other) == 0 && Set(merged.pins.map(\.number)).count == 4, "Merging a backup keeps serials apart")
        assertCheck(ColorPin.suggestedName(for: ParsedColor(hex: "#0A8F86")!).hasSuffix("Teal"), "Suggests a name")
        let withColors = try store.readBackup(at: store.writeBackup(items: [], colors: mine))
        assertCheck(withColors.colors?.pins.count == 3, "Backups hold your colors")

        // 12b. Copying a color
        assertCheck(ColorFormat.allCases.map(\.title) == ["Hex", "RGB", "HSL", "OKLCH", "For AI"], "Five ways to copy a color")
        assertCheck(ColorFormat.hex.text(for: orange) == "#E87E24" && ColorFormat.rgb.text(for: orange) == "rgb(232, 126, 36)", "Copies hex and RGB")
        assertCheck(ColorFormat.hsl.text(for: orange) == "hsl(28, 81%, 53%)" && ColorFormat.oklch.text(for: orange) == "oklch(69.9% 0.161 54.7)", "Copies HSL and OKLCH")
        assertCheck(
            ColorFormat.agent.text(for: orange) == "#E87E24 (exactly this color: rgb(232, 126, 36), hsl(28, 81%, 53%), oklch(69.9% 0.161 54.7); text on it in #000000, contrast 7.4:1)",
            "Tells an AI agent the exact color and which text reads on it: \(ColorFormat.agent.text(for: orange))"
        )
        assertCheck(ColorFormat.agent.text(for: ParsedColor(hex: "#2473D8")!).hasSuffix("text on it in #FFFFFF, contrast 4.6:1)"), "Picks white text for a dark color: \(ColorFormat.agent.text(for: ParsedColor(hex: "#2473D8")!))")
        assertCheck(ColorFormat.allCases.allSatisfy { !$0.text(for: orange).contains("\n") }, "Every way fits on one line")
        var sum: UInt64 = 0xcbf2_9ce4_8422_2325
        for number in 1...ColorAtlas.count {
            for format in ColorFormat.allCases {
                for byte in (format.text(for: ColorAtlas.color(number)!.color) + "\n").utf8 { sum = (sum ^ UInt64(byte)) &* 0x100_0000_01b3 }
            }
        }
        assertCheck(String(sum, radix: 16) == "560b1dd7102a8f38", "All 5,400 colors are written exactly like on Windows and Linux: \(String(sum, radix: 16))")
        try Data("{\"colorFormat\":\"cmyk\"}".utf8).write(to: store.settingsFileURL)
        assertCheck(store.loadSettings().colorFormat == .hex, "A way it doesn't know becomes hex")
        try store.saveSettings(PastabilitySettings(colorFormat: .agent))
        assertCheck(store.loadSettings().colorFormat == .agent, "Remembers how you copy colors")

        // 12c. Only you can read it
        func mode(_ url: URL) throws -> Int { (try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue ?? 0 }
        try store.saveClips([ClipItem(kind: .text, title: "Mine", textContent: "Mine")])
        let kept = try [store.clipsFileURL, store.settingsFileURL, store.colorsFileURL].map(mode)
        assertCheck(kept == [0o600, 0o600, 0o600], "Your files can only be read by you: \(kept.map { String($0, radix: 8) })")
        let folders = try [store.baseDirectory, store.imagesDirectory].map(mode)
        assertCheck(folders == [0o700, 0o700], "So can the folders they are in: \(folders.map { String($0, radix: 8) })")
        let picture = try store.imageURL(for: store.saveImageData(Data([1, 2, 3]), id: UUID()))
        assertCheck(try mode(picture) == 0o600, "And your pictures")

        // 13. The look
        try Data("{\"look\":{\"cardWidth\":9000,\"accentHex\":\"nope\",\"icons\":\"holograms\",\"gap\":4},\"shortcuts\":{\"studio\":null,\"warp\":{\"keyCode\":1,\"modifiers\":9}}}".utf8).write(to: store.settingsFileURL)
        let odd = store.loadSettings()
        assertCheck(odd.look.cardWidth == 240 && odd.look.accentHex == "#E87E24" && odd.look.icons == .stickers && odd.look.gap == 4, "Keeps a damaged look inside its limits")
        assertCheck(odd.shortcuts[.studio] == nil && odd.shortcuts[.shelf] == ShortcutMap.standard[.shelf], "Keeps a shortcut that was turned off, and the usual ones")
        var look = ShelfLook()
        look.accentHex = "#000000"
        look.paperHex = "#101010"
        assertCheck(ParsedColor(hex: look.tidied.accentHex)!.contrast(with: black) > 3 && ParsedColor(hex: look.tidied.paperHex)!.luminance > 0.7, "Colors that would disappear are lifted")
        assertCheck(LookPreset.all.allSatisfy { ShelfLook().wearing($0).accentHex == $0.accent && ShelfLook().wearing($0).paperHex == $0.paper }, "Presets fit the limits as they are")
        assertCheck(ShelfLook().wearing(LookPreset.all[0]) == ShelfLook(), "The original preset is the default look")
        look.galleryOrder = ["code", "gone", "all"]
        assertCheck(look.ordered(["all", "pinned", "code"]) == ["code", "all", "pinned"], "Orders galleries and adds new ones at the end")
        assertCheck(ShelfLook.limits.count == 15, "Every number has limits")

        var dressed = ShelfLook()
        dressed.logo = .noodle
        let reopened = try? JSONDecoder().decode(ShelfLook.self, from: JSONEncoder().encode(dressed))
        assertCheck(reopened?.logo == .noodle && dressed.wearing(LookPreset.all[1]).logo == .noodle, "Your logo is saved, and an ink set leaves it alone")
        let unknown = try? JSONDecoder().decode(ShelfLook.self, from: Data(#"{"logo":"moustache","gap":12}"#.utf8))
        assertCheck(unknown?.logo == .original && unknown?.gap == 12, "A logo this version doesn't know becomes the original")

        // 14. Shortcuts
        var keys = ShortcutMap.standard
        assertCheck(keys.set(KeyCombo(8, .command), for: .shelf) != .saved, "Refuses ⌘C")
        assertCheck(keys.set(KeyCombo(0, []), for: .shelf) != .saved && keys.set(KeyCombo(122, []), for: .shelf) == .saved, "Refuses a bare letter, takes F1")
        assertCheck(keys.set(KeyCombo(12, [.control, .command]), for: .shelf) == .refused("macOS uses that to lock your screen. Try another key."), "Leaves macOS shortcuts alone")
        assertCheck(keys.set(KeyCombo(5, [.control, .command]), for: .shelf) == .swapped(.studio) && keys[.studio] == KeyCombo(122, []), "Swaps keys that are taken")
        assertCheck(keys.set(KeyCombo(21, [.control, .command]), for: .pasteNext) == .swapped(.quickPaste) && keys[.quickPaste] == nil, "A number key takes over from 1 to 9")
        assertCheck(keys.set(KeyCombo(0, [.control, .option]), for: .quickPaste) != .saved && keys.set(KeyCombo(23, [.control, .option]), for: .quickPaste) == .saved, "1 to 9 needs a number")
        let restoredKeys = try JSONDecoder().decode(ShortcutMap.self, from: JSONEncoder().encode(keys))
        assertCheck(restoredKeys == keys, "Shortcuts survive saving")
        let older = try JSONDecoder().decode(ShortcutMap.self, from: Data("{\"shelf\":{\"keyCode\":35,\"modifiers\":9}}".utf8))
        assertCheck(older[.shelf]?.keyCode == 35 && older[.pickColor] == nil && older[.studio] != nil, "Keys you chose win over ones an update brings")
        assertCheck(KeyModifiers([.command, .control, .shift]).symbols == "⌃⇧⌘", "Writes modifiers in menu order")

        // 15. The quiz
        assertCheck(Profile.suggestedOrder(for: [.coding]).first == .code && Profile.suggestedOrder(for: [.design, .coding]).first == .color, "Suggests an order from what you do")
        assertCheck(Set(Profile.suggestedOrder(for: Profile.Purpose.allCases)) == Set(Profile.kinds), "The order always has every kind")
        var profile = Profile()
        profile.purposes = [.design, .coding]
        profile.order = [.color, .code, .image, .text, .link, .file]
        profile.colors = ["#8A63D2", "#2EC47A"]
        profile.energy = .loud
        profile.opening = .keys
        let tuned = profile.applied(to: PastabilitySettings())
        assertCheck(tuned.look.accentHex == "#8A63D2" && tuned.look.copyHex == "#2EC47A" && tuned.look.dashHex == "#C9372C", "Colors follow their priority")
        assertCheck(tuned.look.galleryOrder.prefix(5) == ["all", "color", "code", "pinned", "image"] && tuned.look.dots == 1 && !tuned.islandAutoExpandOnHover, "The answers shape the shelf")
        assertCheck(ColorAtlas.hueName(tuned.look.wallHue) == "Violet", "The wall opens at your favorite color")
        profile.colors = ["#2473D8"]
        assertCheck(profile.applied(to: PastabilitySettings()).look.copyHex == "#E87E24", "The second color is never the same as the first")
        let starters = WorkspaceItem.starterWorkspaces
        let suggested = profile.galleries(replacing: starters + [WorkspaceItem(name: "Wedding")], inUse: [starters[0].id])
        assertCheck(suggested.map(\.name) == ["Work", "Wedding", "Inspiration", "Dev"], "Replaces only unused starter galleries: \(suggested.map(\.name))")
        assertCheck(Profile().galleries(replacing: starters, inUse: []) == starters, "No answers, no changes")
        try store.saveSettings(tuned)
        assertCheck(store.loadSettings() == tuned, "Settings survive saving")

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
