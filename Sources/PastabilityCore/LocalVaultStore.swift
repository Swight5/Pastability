import Foundation

/// Where the shelf lives at the top of the screen.
public enum ShelfPlacement: String, Codable, Sendable, CaseIterable {
    /// In the notch, or beside it while another notch app is running.
    case automatic
    case notch
    case beside
}

public struct PastabilitySettings: Codable, Sendable, Equatable {
    public var maxHistoryCount: Int
    public var notchShelfEnabled: Bool
    public var islandAutoExpandOnHover: Bool
    public var watchDesktopScreenshots: Bool
    public var watchDownloadsScreenshots: Bool
    public var autoBackupToDocuments: Bool
    public var autoPasteOnSelect: Bool
    public var showDockIcon: Bool
    public var blurSensitiveClips: Bool
    public var playSubtleSounds: Bool
    public var excludedBundleIDs: [String]
    public var lastBackupDate: Date?
    public var hasSeenWelcome: Bool
    public var shelfPlacement: ShelfPlacement
    public var quickPasteEnabled: Bool
    public var look: ShelfLook
    public var shortcuts: ShortcutMap
    /// The quiz answers. Empty until someone finishes it.
    public var profile: Profile?
    /// The quiz has been offered once, whether or not it was finished.
    public var hasSeenQuiz: Bool
    /// What a click on the color wall copies.
    public var colorFormat: ColorFormat

    public static let defaultExcludedBundleIDs: [String] = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.apple.keychainaccess",
        "com.bitwarden.desktop",
        "com.lastpass.LastPass",
        "org.keepassxc.keepassxc"
    ]

    enum CodingKeys: String, CodingKey {
        case maxHistoryCount, notchShelfEnabled, islandAutoExpandOnHover
        case watchDesktopScreenshots, watchDownloadsScreenshots, autoBackupToDocuments
        case autoPasteOnSelect, showDockIcon, blurSensitiveClips, playSubtleSounds
        case excludedBundleIDs, lastBackupDate, hasSeenWelcome, shelfPlacement, quickPasteEnabled
        case look, shortcuts, profile, hasSeenQuiz, colorFormat
    }

    public init(
        maxHistoryCount: Int = 5000,
        notchShelfEnabled: Bool = true,
        islandAutoExpandOnHover: Bool = true,
        watchDesktopScreenshots: Bool = false,
        watchDownloadsScreenshots: Bool = false,
        autoBackupToDocuments: Bool = false,
        autoPasteOnSelect: Bool = true,
        showDockIcon: Bool = false,
        blurSensitiveClips: Bool = true,
        playSubtleSounds: Bool = false,
        excludedBundleIDs: [String] = defaultExcludedBundleIDs,
        lastBackupDate: Date? = nil,
        hasSeenWelcome: Bool = false,
        shelfPlacement: ShelfPlacement = .automatic,
        quickPasteEnabled: Bool = true,
        look: ShelfLook = ShelfLook(),
        shortcuts: ShortcutMap = .standard,
        profile: Profile? = nil,
        hasSeenQuiz: Bool = false,
        colorFormat: ColorFormat = .hex
    ) {
        self.maxHistoryCount = maxHistoryCount
        self.notchShelfEnabled = notchShelfEnabled
        self.islandAutoExpandOnHover = islandAutoExpandOnHover
        self.watchDesktopScreenshots = watchDesktopScreenshots
        self.watchDownloadsScreenshots = watchDownloadsScreenshots
        self.autoBackupToDocuments = autoBackupToDocuments
        self.autoPasteOnSelect = autoPasteOnSelect
        self.showDockIcon = showDockIcon
        self.blurSensitiveClips = blurSensitiveClips
        self.playSubtleSounds = playSubtleSounds
        self.excludedBundleIDs = excludedBundleIDs
        self.lastBackupDate = lastBackupDate
        self.hasSeenWelcome = hasSeenWelcome
        self.shelfPlacement = shelfPlacement
        self.quickPasteEnabled = quickPasteEnabled
        self.look = look
        self.shortcuts = shortcuts
        self.profile = profile
        self.hasSeenQuiz = hasSeenQuiz
        self.colorFormat = colorFormat
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.maxHistoryCount = try c.decodeIfPresent(Int.self, forKey: .maxHistoryCount) ?? 5000
        self.notchShelfEnabled = try c.decodeIfPresent(Bool.self, forKey: .notchShelfEnabled) ?? true
        self.islandAutoExpandOnHover = try c.decodeIfPresent(Bool.self, forKey: .islandAutoExpandOnHover) ?? true
        self.watchDesktopScreenshots = try c.decodeIfPresent(Bool.self, forKey: .watchDesktopScreenshots) ?? false
        self.watchDownloadsScreenshots = try c.decodeIfPresent(Bool.self, forKey: .watchDownloadsScreenshots) ?? false
        self.autoBackupToDocuments = try c.decodeIfPresent(Bool.self, forKey: .autoBackupToDocuments) ?? false
        self.autoPasteOnSelect = try c.decodeIfPresent(Bool.self, forKey: .autoPasteOnSelect) ?? true
        self.showDockIcon = try c.decodeIfPresent(Bool.self, forKey: .showDockIcon) ?? false
        self.blurSensitiveClips = try c.decodeIfPresent(Bool.self, forKey: .blurSensitiveClips) ?? true
        self.playSubtleSounds = try c.decodeIfPresent(Bool.self, forKey: .playSubtleSounds) ?? false
        self.excludedBundleIDs = try c.decodeIfPresent([String].self, forKey: .excludedBundleIDs) ?? Self.defaultExcludedBundleIDs
        self.lastBackupDate = try c.decodeIfPresent(Date.self, forKey: .lastBackupDate)
        // A settings file from before the welcome window belongs to someone who already knows the app.
        self.hasSeenWelcome = try c.decodeIfPresent(Bool.self, forKey: .hasSeenWelcome) ?? true
        self.shelfPlacement = (try? c.decodeIfPresent(ShelfPlacement.self, forKey: .shelfPlacement)) ?? .automatic
        self.quickPasteEnabled = try c.decodeIfPresent(Bool.self, forKey: .quickPasteEnabled) ?? true
        self.look = c.value(.look, or: ShelfLook())
        self.shortcuts = c.value(.shortcuts, or: .standard)
        self.profile = (try? c.decodeIfPresent(Profile.self, forKey: .profile)) ?? nil
        self.hasSeenQuiz = c.value(.hasSeenQuiz, or: false)
        self.colorFormat = c.value(.colorFormat, or: .hex)
    }
}

public struct VaultBackupPayload: Codable, Sendable {
    public let version: Int
    public let exportedAt: Date
    public let appName: String
    public let items: [ClipItem]
    /// Your own colors. Backups from before the color wall don't have any.
    public var colors: ColorCollection?
}

public final class LocalVaultStore: Sendable {
    public let baseDirectory: URL
    public let imagesDirectory: URL
    public let clipsFileURL: URL
    public let snippetsFileURL: URL
    public let workspacesFileURL: URL
    public let settingsFileURL: URL
    public let licenseFileURL: URL
    public let colorsFileURL: URL
    public let backupDirectory: URL

    public init(baseDirectory: URL? = nil, backupDirectory: URL? = nil) {
        let fm = FileManager.default
        let appSupport = baseDirectory ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Pastability", isDirectory: true)
        let docsBackup = backupDirectory ?? fm.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Pastability Backups", isDirectory: true)

        self.baseDirectory = appSupport
        self.imagesDirectory = appSupport.appendingPathComponent("Images", isDirectory: true)
        self.clipsFileURL = appSupport.appendingPathComponent("clips.json")
        self.snippetsFileURL = appSupport.appendingPathComponent("snippets.json")
        self.workspacesFileURL = appSupport.appendingPathComponent("workspaces.json")
        self.settingsFileURL = appSupport.appendingPathComponent("settings.json")
        self.licenseFileURL = appSupport.appendingPathComponent("license.json")
        self.colorsFileURL = appSupport.appendingPathComponent("colors.json")
        self.backupDirectory = docsBackup

        for folder in [appSupport, imagesDirectory] {
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        }
    }

    /// Saves a file that only you can read, also when other people have an account on this Mac.
    private func keep(_ data: Data, at url: URL) throws {
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public func loadClips() -> [ClipItem] {
        guard let data = try? Data(contentsOf: clipsFileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([ClipItem].self, from: data)) ?? []
    }

    public func saveClips(_ items: [ClipItem]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(items)
        try keep(data, at: clipsFileURL)
    }

    public func loadSnippets() -> [SnippetItem] {
        guard let data = try? Data(contentsOf: snippetsFileURL) else { return SnippetItem.starterSnippets }
        let decoder = JSONDecoder()
        return (try? decoder.decode([SnippetItem].self, from: data)) ?? SnippetItem.starterSnippets
    }

    public func saveSnippets(_ snippets: [SnippetItem]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(snippets)
        try keep(data, at: snippetsFileURL)
    }

    public func loadWorkspaces() -> [WorkspaceItem] {
        guard let data = try? Data(contentsOf: workspacesFileURL) else { return WorkspaceItem.starterWorkspaces }
        let decoder = JSONDecoder()
        return (try? decoder.decode([WorkspaceItem].self, from: data)) ?? WorkspaceItem.starterWorkspaces
    }

    public func saveWorkspaces(_ workspaces: [WorkspaceItem]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(workspaces)
        try keep(data, at: workspacesFileURL)
    }

    public func loadSettings() -> PastabilitySettings {
        guard let data = try? Data(contentsOf: settingsFileURL) else { return PastabilitySettings() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(PastabilitySettings.self, from: data)) ?? PastabilitySettings()
    }

    public func saveSettings(_ settings: PastabilitySettings) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(settings)
        try keep(data, at: settingsFileURL)
    }

    public func loadColors() -> ColorCollection {
        guard let data = try? Data(contentsOf: colorsFileURL) else { return ColorCollection() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(ColorCollection.self, from: data)) ?? ColorCollection()
    }

    public func saveColors(_ colors: ColorCollection) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try keep(encoder.encode(colors), at: colorsFileURL)
    }

    public func loadLicenseRecord() -> LicenseRecord? {
        guard let data = try? Data(contentsOf: licenseFileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(LicenseRecord.self, from: data)
    }

    public func saveLicenseRecord(_ record: LicenseRecord) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try keep(encoder.encode(record), at: licenseFileURL)
    }

    public func saveImageData(_ pngData: Data, id: UUID) throws -> String {
        let fileName = "\(id.uuidString).png"
        let destination = imagesDirectory.appendingPathComponent(fileName)
        try keep(pngData, at: destination)
        return fileName
    }

    public func imageURL(for fileName: String) -> URL {
        imagesDirectory.appendingPathComponent(fileName)
    }

    public func deleteImage(named fileName: String?) {
        guard let fileName else { return }
        let url = imagesDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
    }

    @discardableResult
    public func writeBackup(items: [ClipItem], colors: ColorCollection? = nil) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let stamp = formatter.string(from: Date())
        let url = backupDirectory.appendingPathComponent("pastability-backup-\(stamp).json")

        let payload = VaultBackupPayload(
            version: 2,
            exportedAt: Date(),
            appName: "Pastability",
            items: items,
            colors: colors
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(payload)
        try data.write(to: url, options: .atomic)
        return url
    }

    public func readBackup(at url: URL) throws -> VaultBackupPayload {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(VaultBackupPayload.self, from: Data(contentsOf: url))
    }

    /// The clips from a backup that are not already in the vault.
    /// Backups hold no image files, so an image clip comes back only if its picture is still
    /// on disk or its recognized text can stand in for it.
    public func clipsToRestore(from payload: VaultBackupPayload, existing: [ClipItem]) -> [ClipItem] {
        var ids = Set(existing.map(\.id))
        var hashes = Set(existing.map(\.contentHash))
        return payload.items.compactMap { clip in
            guard !ids.contains(clip.id), !hashes.contains(clip.contentHash) else { return nil }
            var clip = clip
            if let fileName = clip.imageFileName,
               !FileManager.default.fileExists(atPath: imageURL(for: fileName).path) {
                clip.imageFileName = nil
                if (clip.ocrText ?? "").isEmpty { return nil }
            }
            ids.insert(clip.id)
            hashes.insert(clip.contentHash)
            return clip
        }
    }
}
