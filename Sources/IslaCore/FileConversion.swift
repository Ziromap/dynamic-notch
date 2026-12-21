import Foundation

/// What a shelved file can be converted to, and where the copy goes. The original is never touched.
public enum FileConversion {
    public static let images: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "gif", "webp", "bmp"]
    public static let videos: Set<String> = ["mov", "mp4", "m4v"]
    public static let audio: Set<String> = ["wav", "aif", "aiff", "caf", "mp3", "m4a"]

    public enum Kind: String, CaseIterable, Sendable { case images, videos, audio }

    public static func kind(of ext: String) -> Kind? {
        let ext = ext.lowercased()
        return images.contains(ext) ? .images : videos.contains(ext) ? .videos : audio.contains(ext) ? .audio : nil
    }

    /// For several files at once: each kind present, with every format at least one of its files can take.
    public static func batchOptions(for exts: [String]) -> [(kind: Kind, targets: [String])] {
        Kind.allCases.compactMap { kind in
            var targets: [String] = []
            for ext in exts where self.kind(of: ext) == kind {
                for target in self.targets(for: ext) where !targets.contains(target) { targets.append(target) }
            }
            let order = ["jpg", "png", "heic", "pdf", "mp4", "m4a"]
            return targets.isEmpty ? nil : (kind, targets.sorted { order.firstIndex(of: $0)! < order.firstIndex(of: $1)! })
        }
    }

    /// Formats offered for a file with this extension, its own left out.
    public static func targets(for ext: String) -> [String] {
        let ext = ext.lowercased()
        let options: [String]
        if images.contains(ext) { options = ["jpg", "png", "heic", "pdf"] }
        else if videos.contains(ext) { options = ["mp4", "m4a"] }
        else if audio.contains(ext) { options = ["m4a"] }
        else { return [] }
        let same: Set<String> = ext == "jpeg" ? ["jpg"] : ext == "heif" ? ["heic"] : [ext]
        return options.filter { !same.contains($0) }
    }

    /// Beside the original with the new extension; "name 2.jpg", "name 3.jpg"… if that's taken.
    public static func output(for file: URL, as ext: String, in folder: URL? = nil, exists: (URL) -> Bool) -> URL {
        let folder = folder ?? file.deletingLastPathComponent()
        let base = file.deletingPathExtension().lastPathComponent
        var candidate = folder.appending(path: "\(base).\(ext)")
        var n = 2
        while exists(candidate) {
            candidate = folder.appending(path: "\(base) \(n).\(ext)")
            n += 1
        }
        return candidate
    }
}
