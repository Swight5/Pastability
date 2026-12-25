import CryptoKit
import Foundation
import PastabilityCore

// Seller-side tool. Creates the signing key once, then issues a license per customer.
// The private key is kept outside the repository: anyone who has it can make valid licenses.

let environment = ProcessInfo.processInfo.environment
let signingDirectory = environment["PASTABILITY_SIGNING_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    ?? URL.applicationSupportDirectory.appending(path: "Pastability Signing", directoryHint: .isDirectory)
let privateKeyURL = signingDirectory.appending(path: "license-private-key")
let publicKeySource = URL(fileURLWithPath: "Sources/PastabilityCore/LicensePublicKey.swift")

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
    exit(1)
}

func loadPrivateKey() -> Curve25519.Signing.PrivateKey {
    guard let text = try? String(contentsOf: privateKeyURL, encoding: .utf8),
          let data = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: data)
    else { fail("No signing key at \(privateKeyURL.path). Run: swift run PastabilityLicense keygen") }
    return key
}

func keygen() throws {
    guard !FileManager.default.fileExists(atPath: privateKeyURL.path) else {
        fail("A signing key already exists at \(privateKeyURL.path). Replacing it would invalidate every license you have sold.")
    }
    guard FileManager.default.fileExists(atPath: publicKeySource.path) else {
        fail("Run this from the Pastability project folder.")
    }
    let key = Curve25519.Signing.PrivateKey()
    try FileManager.default.createDirectory(
        at: signingDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
    )
    guard FileManager.default.createFile(
        atPath: privateKeyURL.path,
        contents: Data(key.rawRepresentation.base64EncodedString().utf8),
        attributes: [.posixPermissions: 0o600]
    ) else { fail("Could not write \(privateKeyURL.path)") }

    let source = try String(contentsOf: publicKeySource, encoding: .utf8)
    let publicKey = key.publicKey.rawRepresentation.base64EncodedString()
    let updated = source.replacing(/static let base64: String\? = .*/, with: "static let base64: String? = \"\(publicKey)\"")
    try updated.write(to: publicKeySource, atomically: true, encoding: .utf8)

    print("""
    Private key: \(privateKeyURL.path)
      Back this up somewhere safe and never share it.
    Public key written to \(publicKeySource.path)
      Rebuild the app to turn on the \(LicenseConfig.trialDays)-day trial and licensing.
    """)
}

switch CommandLine.arguments.dropFirst().first {
case "keygen":
    try keygen()
case "issue":
    let name = CommandLine.arguments.dropFirst(2).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    guard !name.isEmpty else { fail("Usage: swift run PastabilityLicense issue \"Customer Name\"") }
    print(try LicenseCodec.issue(License(licensee: name), signedWith: loadPrivateKey()))
default:
    print("""
    swift run PastabilityLicense keygen                  Create your signing key (once)
    swift run PastabilityLicense issue "Customer Name"   Print a license key for a customer
    """)
}
