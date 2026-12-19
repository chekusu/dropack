import XCTest
@testable import RelayCore

final class MediaPolicyTests: XCTestCase {
    func testUnsafeArchivePathsAreRejected() {
        for path in ["../photo.jpg", "/photo.jpg", "a/../../photo.jpg", "a\\..\\photo.jpg", "C:\\photo.jpg", "a/./b.jpg", "a//b.jpg", "a\0b.jpg"] {
            XCTAssertFalse(MediaPolicy.isSafeRelativePath(path), path)
        }
        XCTAssertTrue(MediaPolicy.isSafeRelativePath("旅行/第二天/IMG_0001.HEIC"))
    }

    func testResourceForksAndHiddenMetadataAreIgnored() {
        for path in ["__MACOSX/IMG.jpg", "Trip/._IMG.jpg", ".DS_Store", "Trip/.cache/photo.jpg"] {
            XCTAssertTrue(MediaPolicy.shouldIgnore(path), path)
        }
        XCTAssertFalse(MediaPolicy.shouldIgnore("旅行/IMG.jpg"))
    }

    func testOnlySupportedMediaFormatsAreQueued() {
        XCTAssertEqual(MediaPolicy.kind(for: "trip/IMG.HEIC"), .photo)
        XCTAssertEqual(MediaPolicy.kind(for: "trip/MOV.Mp4"), .video)
        XCTAssertNil(MediaPolicy.kind(for: "index.txt"))
        XCTAssertNil(MediaPolicy.kind(for: "trip.zip"))
    }

    func testSonyClipThumbnailsAndProxiesAreNotSeparateMedia() {
        for path in ["Card/PRIVATE/M4ROOT/THMBNL/C0001T01.JPG", "PRIVATE/M4ROOT/SUB/C0001S03.MP4",
                     "M4ROOT/thmbnl/C0002T01.jpg"] {
            XCTAssertTrue(MediaPolicy.isCameraSidecar(path), path)
        }
        for path in ["PRIVATE/M4ROOT/CLIP/C0001.MP4", "DCIM/100MSDCF/DSC00001.JPG", "THMBNL/C0001T01.JPG",
                     "Trip/SUB/clip.mp4", "M4ROOT/C0001.MP4"] {
            XCTAssertFalse(MediaPolicy.isCameraSidecar(path), path)
        }
    }

    func testCameraPreviewsStayInsideTheChosenFolder() {
        let sony = MediaPolicy.cameraPreviewCandidates(forVideo: "PRIVATE/M4ROOT/CLIP/C0001.MP4")
        XCTAssertEqual(sony.beforeFrame, ["PRIVATE/M4ROOT/THMBNL/C0001T01.JPG"])
        XCTAssertEqual(sony.afterFrame, ["PRIVATE/M4ROOT/CLIP/C0001.THM"])
        XCTAssertEqual(MediaPolicy.cameraPreviewCandidates(forVideo: "CLIP/C0002.MP4").beforeFrame, ["THMBNL/C0002T01.JPG"])
        let gopro = MediaPolicy.cameraPreviewCandidates(forVideo: "DCIM/100GOPRO/GX010001.MP4")
        XCTAssertEqual(gopro.beforeFrame, [])
        XCTAssertEqual(gopro.afterFrame, ["DCIM/100GOPRO/GX010001.THM"])
        XCTAssertEqual(MediaPolicy.cameraPreviewCandidates(forVideo: "clip.mov").afterFrame, ["clip.THM"])
        for path in ["../CLIP/C0001.MP4", "DCIM/DSC00001.JPG", ""] {
            let none = MediaPolicy.cameraPreviewCandidates(forVideo: path)
            XCTAssertTrue(none.beforeFrame.isEmpty && none.afterFrame.isEmpty, path)
        }
        for candidate in sony.beforeFrame + sony.afterFrame + gopro.afterFrame {
            XCTAssertTrue(MediaPolicy.isSafeRelativePath(candidate), candidate)
        }
    }
}
