import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics

/// Serial, disk-backed previews. A scrolling grid never retains original media
/// bytes or extracts several video originals at once.
actor ReceivedThumbnailService {
    let directory: URL
    private let loader = MediaThumbnailLoader()
    private let sourceService = MediaSourceService()
    private var tail: Task<URL?, Never>?

    init(directory: URL) { self.directory = directory }

    func load(item: ImportItem, source: SourceDescriptor) async -> URL? {
        await enqueue(item: item) { [weak self] in
            guard let self else { return nil }
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: source.bookmark, options: .withoutUI,
                                     relativeTo: nil, bookmarkDataIsStale: &stale), !stale else { return nil }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return await self.render(item: item, source: url, kind: source.kind)
        }
    }

    /// While a folder is still being scanned there is no bookmark yet; the
    /// caller keeps the folder's access open. The cache key is the same item ID,
    /// so the finished import grid reuses every tile drawn during the scan.
    func load(item: ImportItem, folder: URL) async -> URL? {
        await enqueue(item: item) { [weak self] in
            guard let self else { return nil }
            return await self.render(item: item, source: folder, kind: .folder)
        }
    }

    func cache(_ image: CGImage, item: ImportItem) -> URL? {
        let destination = path(item)
        do { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        catch { return nil }
        guard let output = CGImageDestinationCreateWithURL(destination as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(output) ? destination : nil
    }

    nonisolated func cachedURL(for item: ImportItem) -> URL? {
        let destination = path(item)
        return FileManager.default.fileExists(atPath: destination.path) ? destination : nil
    }

    /// One render at a time, in request order. A tile that scrolls away cancels
    /// its own request, so a fast scroll does not leave a long queue behind it.
    private func enqueue(item: ImportItem, render: @escaping @Sendable () async -> URL?) async -> URL? {
        if let cached = cachedURL(for: item) { return cached }
        let previous = tail
        let next = Task {
            _ = await previous?.value
            guard !Task.isCancelled else { return nil as URL? }
            return await render()
        }
        tail = next
        return await withTaskCancellationHandler { await next.value } onCancel: { next.cancel() }
    }

    private func render(item: ImportItem, source: URL, kind: SourceKind) async -> URL? {
        if let cached = cachedURL(for: item) { return cached }
        guard !Task.isCancelled else { return nil }
        // A camera's own clip JPEG is tiny; a 4K camera original can take seconds.
        let camera = await sourceService.cameraPreviews(item: item, source: source, kind: kind)
        for preview in camera.beforeFrame {
            if let bitmap = await loader.thumbnail(fileURL: preview, kind: .photo) { return cache(bitmap, item: item) }
        }
        guard !Task.isCancelled else { return nil }
        let scratch = directory.appendingPathComponent("scratch", isDirectory: true)
        if let file = try? await sourceService.previewFile(item: item, source: source, kind: kind, directory: scratch) {
            defer { if kind == .zip { try? FileManager.default.removeItem(at: file) } }
            if let bitmap = await loader.thumbnail(fileURL: file, kind: item.previewPath == nil ? item.kind : .photo) {
                return cache(bitmap, item: item)
            }
        }
        for preview in camera.afterFrame where !Task.isCancelled {
            if let bitmap = await loader.thumbnail(fileURL: preview, kind: .photo) { return cache(bitmap, item: item) }
        }
        return nil
    }

    private nonisolated func path(_ item: ImportItem) -> URL {
        let key = item.contentIdentity ?? item.id
        let digest = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest + ".jpg")
    }
}
