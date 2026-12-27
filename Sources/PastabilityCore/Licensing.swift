import CryptoKit
import Foundation

public enum LicenseConfig {
    public static let publicKeyBase64: String? = LicensePublicKey.base64
    /// Where "Buy Pastability Pro" goes. The button stays hidden until this is set.
    public static let purchaseURL: URL? = nil
    public static let trialDays = 14
    public static let freeSnippetLimit = 10
}

public struct License: Codable, Sendable, Equatable {
    public let id: String
    public let licensee: String
    public let issuedAt: Date

    public init(id: String = UUID().uuidString, licensee: String, issuedAt: Date = Date()) {
        self.id = id
        self.licensee = licensee
        self.issuedAt = issuedAt
    }
}

public enum LicenseError: Error, Equatable {
    case malformed
    case badSignature
}

/// Offline license keys: `PSTB1.<payload>.<signature>`, signed with Ed25519.
/// The app only holds the public key, so checking a license never needs a network request.
public enum LicenseCodec {
    private static let prefix = "PSTB1"

    public static func issue(_ license: License, signedWith privateKey: Curve25519.Signing.PrivateKey) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let signedPart = "\(prefix).\(base64URL(try encoder.encode(license)))"
        let signature = try privateKey.signature(for: Data(signedPart.utf8))
        return "\(signedPart).\(base64URL(signature))"
    }

    public static func verify(_ rawKey: String, publicKeyBase64: String) throws -> License {
        // Email clients wrap long keys, so ignore any whitespace inside them.
        let key = rawKey.filter { !$0.isWhitespace }
        let parts = key.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[0] == prefix,
              let payload = dataFromBase64URL(parts[1]),
              let signature = dataFromBase64URL(parts[2]),
              let publicKeyData = Data(base64Encoded: publicKeyBase64),
              let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
        else { throw LicenseError.malformed }

        guard publicKey.isValidSignature(signature, for: Data("\(parts[0]).\(parts[1])".utf8)) else {
            throw LicenseError.badSignature
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let license = try? decoder.decode(License.self, from: payload) else { throw LicenseError.malformed }
        return license
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func dataFromBase64URL(_ text: String) -> Data? {
        var base64 = text
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }
}

/// What is saved on disk about this copy's license and trial.
public struct LicenseRecord: Codable, Sendable, Equatable {
    public var trialStartedAt: Date
    public var licenseKey: String?

    public init(trialStartedAt: Date = Date(), licenseKey: String? = nil) {
        self.trialStartedAt = trialStartedAt
        self.licenseKey = licenseKey
    }
}

public enum PlanStatus: Sendable, Equatable {
    /// This build has no public key, so nothing is locked.
    case unrestricted
    case trial(daysLeft: Int)
    case free
    case pro(License)

    public var hasPro: Bool { self != .free }

    public static func evaluate(
        record: LicenseRecord,
        publicKeyBase64: String? = LicenseConfig.publicKeyBase64,
        now: Date = Date()
    ) -> PlanStatus {
        guard let publicKeyBase64 else { return .unrestricted }
        if let key = record.licenseKey,
           let license = try? LicenseCodec.verify(key, publicKeyBase64: publicKeyBase64) {
            return .pro(license)
        }
        let elapsedDays = Int(now.timeIntervalSince(record.trialStartedAt) / 86_400)
        let daysLeft = min(LicenseConfig.trialDays, LicenseConfig.trialDays - elapsedDays)
        return daysLeft > 0 ? .trial(daysLeft: daysLeft) : .free
    }
}

public enum ProFeature: String, CaseIterable, Identifiable, Sendable {
    case transforms
    case pasteQueue
    case workspaces
    case snippets
    case insights

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .transforms: "All \(SmartActionID.allCases.count) transforms"
        case .pasteQueue: "Paste queue"
        case .workspaces: "Your own galleries"
        case .snippets: "Unlimited snippets"
        case .insights: "Insights"
        }
    }

    public var detail: String {
        switch self {
        case .transforms: "JSON, JWT, CSV, Base64, on-device summaries and more. Free includes \(SmartActionID.freeActions.count)."
        case .pasteQueue: "Line up several clips, then paste them in order with one shortcut."
        case .workspaces: "Add as many of your own as you like, each with its sticker and color."
        case .snippets: "Free keeps up to \(LicenseConfig.freeSnippetLimit)."
        case .insights: "See what you save, where it comes from and what you reuse."
        }
    }

    public var symbolName: String {
        switch self {
        case .transforms: "wand.and.stars"
        case .pasteQueue: "list.number"
        case .workspaces: "folder"
        case .snippets: "text.quote"
        case .insights: "chart.bar"
        }
    }
}

extension SmartActionID {
    public static let freeActions: Set<SmartActionID> = [
        .cleanPDFBreaks, .stripURLTracking, .plainTextClean, .redactSecrets, .uppercase, .lowercase
    ]
}
