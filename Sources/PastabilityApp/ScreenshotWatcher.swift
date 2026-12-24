import Foundation
import os

/// Fully off-main-thread screenshot watcher so macOS TCC permission prompts on
/// ~/Desktop or ~/Downloads NEVER block or freeze the Pastability UI thread.
nonisolated final class ScreenshotWatcher: @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.pastability.app", category: "ScreenshotWatcher")

    private struct FolderWatch {
        let url: URL
        let fileDescriptor: CInt
        let source: DispatchSourceFileSystemObject
    }

    private let queue = DispatchQueue(label: "com.pastability.screenshotwatcher", qos: .utility)
    private var watches: [FolderWatch] = []
    private var knownFiles: Set<String> = []
    private let onNewScreenshot: @MainActor @Sendable (URL) -> Void

    init(onNewScreenshot: @escaping @MainActor @Sendable (URL) -> Void) {
        self.onNewScreenshot = onNewScreenshot
    }

    func configure(watchDesktop: Bool, watchDownloads: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            self.stopOnQueue()
            guard watchDesktop || watchDownloads else { return }

            let fm = FileManager.default
            var folders: [URL] = []
            if watchDesktop, let desktop = fm.urls(for: .desktopDirectory, in: .userDomainMask).first {
                folders.append(desktop)
            }
            if watchDownloads, let downloads = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                folders.append(downloads)
            }

            for folder in folders {
                self.seedKnownFiles(in: folder)
                self.startWatching(folder)
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.stopOnQueue()
        }
    }

    private func stopOnQueue() {
        for watch in watches {
            watch.source.cancel()
        }
        watches.removeAll()
    }

    private func seedKnownFiles(in folder: URL) {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else { return }
        for url in urls {
            knownFiles.insert(url.path)
        }
    }

    private func startWatching(_ folder: URL) {
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else {
            Self.logger.notice("Skipping screenshot watch for \(folder.lastPathComponent, privacy: .public)")
            return
        }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename],
            queue: queue
        )

        source.setEventHandler { [weak self] in
            self?.scanForNewScreenshots(in: folder)
        }

        source.setCancelHandler {
            close(fd)
        }

        source.resume()
        watches.append(FolderWatch(url: folder, fileDescriptor: fd, source: source))
    }

    private func scanForNewScreenshots(in folder: URL) {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let now = Date()
        for url in urls {
            guard !knownFiles.contains(url.path) else { continue }
            knownFiles.insert(url.path)

            let name = url.lastPathComponent
            let ext = url.pathExtension.lowercased()
            let isImage = ext == "png" || ext == "jpg" || ext == "jpeg"
            let looksLikeScreenshot = name.localizedCaseInsensitiveContains("screenshot")
                || name.localizedCaseInsensitiveContains("screen shot")
                || name.localizedCaseInsensitiveContains("cleanshot")

            guard isImage && looksLikeScreenshot else { continue }

            if let values = try? url.resourceValues(forKeys: [.creationDateKey]),
               let created = values.creationDate,
               now.timeIntervalSince(created) > 120 {
                continue
            }

            let callback = self.onNewScreenshot
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                callback(url)
            }
        }
    }
}
