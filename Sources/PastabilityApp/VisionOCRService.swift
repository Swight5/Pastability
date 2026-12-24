import AppKit
import Foundation
import os
import Vision

nonisolated struct VisionOCRService: Sendable {
    private static let logger = Logger(subsystem: "com.pastability.app", category: "VisionOCR")

    @concurrent
    func recognizeText(in imageData: Data) async -> String? {
        guard let image = NSImage(data: imageData),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return nil }
        return recognizeText(in: cgImage)
    }

    @concurrent
    func recognizeText(at url: URL) async -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return await recognizeText(in: data)
    }

    @concurrent
    func captureScreenRegionAndExtractText() async -> (text: String, imageData: Data)? {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("pastability-ocr-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", "-r", tempURL.path]

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            Self.logger.error("screencapture launch failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }

        guard process.terminationStatus == 0,
              FileManager.default.fileExists(atPath: tempURL.path),
              let data = try? Data(contentsOf: tempURL),
              !data.isEmpty
        else {
            return nil
        }

        let extracted = await recognizeText(in: data) ?? ""
        return (extracted, data)
    }

    private func recognizeText(in cgImage: CGImage) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            let lines = (request.results ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            let joined = lines.joined(separator: "\n")
            return joined.isEmpty ? nil : joined
        } catch {
            Self.logger.error("Vision OCR failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
