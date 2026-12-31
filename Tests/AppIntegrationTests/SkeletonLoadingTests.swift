import SwiftUI
import UIKit
import XCTest
@testable import Dropack

/// First load, empty, failure and retry are separate states, and placeholders
/// take exactly the room of the content that replaces them.
@MainActor
final class SkeletonLoadingTests: XCTestCase {
    private var root: URL!
    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    func testAFirstLaunchHasNoAlbumsToWaitFor() async throws {
        let controller = PackageController(service: PhotoPackageService(root: root))
        XCTAssertFalse(controller.isLoadingLibrary, "Nothing is stored, so the empty state is already true.")
        try await waitUntilIdle(controller)
        XCTAssertFalse(controller.isLoadingLibrary)
        XCTAssertTrue(controller.library.isEmpty)
        XCTAssertNil(controller.libraryError)
    }

    func testStoredAlbumsLoadBeforeTheListCanLookEmptyAndRefreshKeepsThem() async throws {
        let service = PhotoPackageService(root: root)
        let job = try await service.create(assetIdentifiers: ["a", "b"])
        let controller = PackageController(service: service)
        XCTAssertTrue(controller.library.isEmpty)
        XCTAssertTrue(controller.isLoadingLibrary)
        try await waitUntilIdle(controller)
        XCTAssertFalse(controller.isLoadingLibrary)
        XCTAssertEqual(controller.library.map(\.id), [job.id])

        let refresh = Task { await controller.refreshLibrary() }
        await Task.yield()
        XCTAssertFalse(controller.isLoadingLibrary, "A refresh keeps the albums already shown.")
        XCTAssertEqual(controller.library.map(\.id), [job.id])
        await refresh.value
    }

    func testAnUnreadableLibraryReportsAnErrorUntilRetrySucceeds() async throws {
        // A file where the library folder belongs makes every read fail.
        try Data("not a folder".utf8).write(to: root)
        let controller = PackageController(service: PhotoPackageService(root: root))
        try await waitUntilIdle(controller)
        XCTAssertNotNil(controller.libraryError)
        XCTAssertFalse(controller.isLoadingLibrary)

        await controller.retryLibrary()
        XCTAssertNotNil(controller.libraryError, "A failed retry returns to the error, not to an empty list.")
        XCTAssertFalse(controller.isLoadingLibrary)

        try FileManager.default.removeItem(at: root)
        await controller.retryLibrary()
        XCTAssertNil(controller.libraryError)
        XCTAssertFalse(controller.isLoadingLibrary)
    }

    func testPlaceholdersKeepTheLoadedSizes() async throws {
        let service = PhotoPackageService(root: root)
        _ = try await service.create(assetIdentifiers: ["a", "b"])
        let job = try await service.create(assetIdentifiers: (0..<7).map { "photo-\($0)" })
        let controller = PackageController(service: service)
        try await waitUntilIdle(controller)
        XCTAssertEqual(controller.library.count, 2)
        let summary = AlbumDetailText.summary(PackageLibraryEntry(job: job))

        for size in [DynamicTypeSize.large, .xxxLarge] {
            // The narrowest width wraps the summary whatever this device is called.
            for width: CGFloat in [220, 327, 382] {
                if width > 220 {
                    let rows = height(PackageLibraryView(package: controller, onOpen: { _ in }), width: width, size: size)
                    XCTAssertEqual(height(PackageLibrarySkeleton(count: 2), width: width, size: size), rows, accuracy: 1)
                }
                let page = PackageLibraryDetailView(package: controller, packageID: job.id, onShare: { _ in }, onResume: {},
                    onDelete: {}, onRename: {}, onReselect: {}, onDetails: {}, onUpdated: { _ in },
                    onPreview: { _, _ in }, actionsDisabled: false)
                let loaded = height(page, width: width, size: size)
                XCTAssertEqual(height(AlbumDetailSkeleton(count: 7, summary: summary), width: width, size: size),
                               loaded, accuracy: 1)
                XCTAssertEqual(height(AlbumDetailSkeleton(count: 7, title: job.displayTitle, summary: summary),
                                      width: width, size: size), loaded, accuracy: 1)
            }
        }
    }

    func testANewAlbumsDatesHaveRoomBeforeTheyAreKnown() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = try (0..<2).map { index -> URL in
            let file = folder.appendingPathComponent("\(index).jpg")
            try UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8 + index)).jpegData(withCompressionQuality: 0.8) {
                UIColor.red.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            }.write(to: file)
            return file
        }
        let service = PhotoPackageService(root: root)
        let job = try await service.create(fileURLs: files)
        let entry = PackageLibraryEntry(job: job)
        XCTAssertEqual(AlbumDetailText.summary(entry).components(separatedBy: "\n").count, 2)

        let controller = PackageController(service: service)
        try await waitUntilIdle(controller)
        let page = PackageLibraryDetailView(package: controller, packageID: job.id, onShare: { _ in }, onResume: {},
            onDelete: {}, onRename: {}, onReselect: {}, onDetails: {}, onUpdated: { _ in },
            onPreview: { _, _ in }, actionsDisabled: false)
        XCTAssertEqual(height(AlbumDetailSkeleton(count: 2, summary: AlbumDetailText.expectedSummary(count: 2)), width: 354, size: .large),
                       height(page, width: 354, size: .large), accuracy: 1)

        var undated = job
        for index in undated.assets.indices { undated.assets[index].captureDate = nil }
        XCTAssertEqual(AlbumDetailText.summary(PackageLibraryEntry(job: undated), isReadingDates: true)
            .components(separatedBy: "\n").count, 2, "The line is kept while dates are being read.")
    }

    private func height<Content: View>(_ view: Content, width: CGFloat, size: DynamicTypeSize) -> CGFloat {
        let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, size)
            .environment(\.horizontalSizeClass, .compact))
        return host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    private func waitUntilIdle(_ controller: PackageController) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while controller.isBusy && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(controller.isBusy)
    }
}
