import Foundation

public enum MediaPolicy {
    public static func kind(for path: String) -> MediaKind? {
        switch (path as NSString).pathExtension.lowercased() {
        case "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "gif", "bmp", "dng": return .photo
        case "mov", "mp4", "m4v": return .video
        default: return nil
        }
    }

    public static func isSafeRelativePath(_ path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.hasPrefix("\\"), !path.contains("\0") else { return false }
        let parts = path.replacingOccurrences(of: "\\", with: "/").split(separator: "/", omittingEmptySubsequences: false)
        guard !parts.contains(".."), !parts.contains("."), !parts.contains(""),
              !(parts.first?.contains(":") ?? false) else { return false }
        return true
    }

    public static func shouldIgnore(_ path: String) -> Bool {
        path.replacingOccurrences(of: "\\", with: "/").split(separator: "/").contains {
            $0 == "__MACOSX" || $0.hasPrefix(".")
        }
    }

    /// Sony cameras keep a small JPEG per clip in M4ROOT/THMBNL and optional
    /// low-resolution proxy copies in M4ROOT/SUB. Neither is a separate photo or
    /// video. `path` may start with the chosen folder's own name, so opening the
    /// card, PRIVATE or M4ROOT itself all recognise the same files.
    public static func isCameraSidecar(_ path: String) -> Bool {
        let parts = path.replacingOccurrences(of: "\\", with: "/").split(separator: "/").map { $0.uppercased() }
        guard parts.count >= 3 else { return false }
        for index in 0..<(parts.count - 2) where parts[index] == "M4ROOT" {
            if parts[index + 1] == "THMBNL" || parts[index + 1] == "SUB" { return true }
        }
        return false
    }

    /// Small camera-made JPEGs that show a video clip without opening the clip,
    /// as paths relative to the same root, best first: Sony CLIP/C0001.MP4 has
    /// THMBNL/C0001T01.JPG; GoPro and older Canon cameras write C0001.THM next
    /// to the clip. A path never leaves the chosen folder.
    public static func cameraPreviewCandidates(forVideo path: String) -> (beforeFrame: [String], afterFrame: [String]) {
        let normalized = path.replacingOccurrences(of: "\\", with: "/")
        guard isSafeRelativePath(normalized), kind(for: normalized) == .video else { return ([], []) }
        var parts = normalized.split(separator: "/").map(String.init)
        let file = parts.removeLast()
        let stem = (file as NSString).deletingPathExtension
        guard !stem.isEmpty else { return ([], []) }
        var before: [String] = []
        if let folder = parts.last, folder.uppercased() == "CLIP" {
            before.append((parts.dropLast() + ["THMBNL", stem + "T01.JPG"]).joined(separator: "/"))
        }
        let thm = (parts + [stem + ".THM"]).joined(separator: "/")
        return (before, [thm])
    }
}
