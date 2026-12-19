import XCTest
@testable import RelayCore

final class ImportSelectionTests: XCTestCase {
    private func job(_ states: [ItemState], purpose: ImportPurpose = .oneTimeImport) -> ImportJob {
        let items = states.enumerated().map { index, state in
            ImportItem(id: "item-\(index)", relativePath: "C000\(index).MP4", kind: .video,
                       byteCount: 4, state: state)
        }
        var job = ImportJob(source: .init(kind: .folder, name: "Card", bookmark: Data()), items: items)
        job.purpose = purpose
        return job
    }

    func testLeavingFilesOutOnlyTouchesFilesThatAreStillToSave() {
        var value = job([.pending, .pending, .saved, .failed, .uncertain])
        XCTAssertTrue(value.setSelected(Set(value.items.map(\.id)), selected: false))
        XCTAssertEqual(value.items.map(\.state), [.skipped, .skipped, .saved, .failed, .uncertain])
        XCTAssertEqual(value.pendingCount, 0)
        XCTAssertEqual(value.selectableCount, 2)
        XCTAssertEqual(value.chosenCount, 3)
        XCTAssertTrue(value.setSelected(["item-1"], selected: true))
        XCTAssertEqual(value.items.map(\.state), [.skipped, .pending, .saved, .failed, .uncertain])
        XCTAssertFalse(value.setSelected(["item-1", "item-2"], selected: true), "Already chosen and saved files stay as they are.")
    }

    func testSkippedFilesDoNotKeepAnImportUnfinishedAndCanBeChosenLater() {
        var value = job([.pending, .pending, .pending])
        value.setSelected(["item-0", "item-2"], selected: false)
        value.items[1].state = .saved
        XCTAssertFalse(value.hasUnresolvedItems)
        value.phase = .completed
        XCTAssertEqual(AlbumDetailPolicy.primaryAction(for: value), .finish)
        value.setSelected(["item-2"], selected: true)
        XCTAssertEqual(value.phase, .paused)
        XCTAssertTrue(value.hasUnresolvedItems)
        XCTAssertEqual(AlbumDetailPolicy.primaryAction(for: value), .save)
    }

    func testSharedAlbumsAlwaysSyncEveryFile() {
        var value = job([.pending, .pending], purpose: .sharedAlbum)
        XCTAssertFalse(value.setSelected(["item-0"], selected: false))
        XCTAssertEqual(value.pendingCount, 2)
    }

    func testSkippedStateSurvivesTheCheckpoint() throws {
        var value = job([.pending, .pending])
        value.setSelected(["item-1"], selected: false)
        let decoded = try JSONDecoder().decode(ImportJob.self, from: JSONEncoder().encode(value))
        XCTAssertEqual(decoded.items.map(\.state), [.pending, .skipped])
    }
}
