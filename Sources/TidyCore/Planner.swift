import CryptoKit
import Foundation
import UniformTypeIdentifiers

public enum Bucket: String, CaseIterable, Codable, Sendable {
    case projects = "Projects", images = "Images", videos = "Videos", audio = "Audio"
    case docs = "Docs", code = "Code", archives = "Archives", installers = "Installers"
    case misc = "Misc", duplicates = "_Duplicates"
}

public struct PlannedMove: Sendable, Equatable {
    public let source: URL
    public let category: Bucket
    public var destination: URL {
        source.deletingLastPathComponent()
            .appendingPathComponent(category.rawValue)
            .appendingPathComponent(source.lastPathComponent)
    }
}

public struct Refusal: Error, Equatable, Sendable {
    public let reason: String
}

public enum Planner {
    static let markers: Set<String> = [
        ".git", "package.json", "Cargo.toml", "go.mod", "pyproject.toml", "requirements.txt",
        "Package.swift", "pom.xml", "build.gradle", "Gemfile", "composer.json",
    ]
    static let partialDownloads: Set<String> = ["crdownload", "part", "download", "partial"]

    public static func projectMarker(in folder: URL) -> String? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.first {
            markers.contains($0) || $0.hasSuffix(".xcodeproj") || $0.hasSuffix(".xcworkspace")
        }
    }

    /// Why this folder must not be reorganized, or nil if it is safe.
    public static func refusal(for folder: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Refusal? {
        let url = folder.standardizedFileURL.resolvingSymlinksInPath()
        let path = url.path
        let homePath = home.standardizedFileURL.resolvingSymlinksInPath().path

        if path == "/" || path == homePath { return Refusal(reason: "Too big to touch. Open a folder inside it.") }
        let iCloud = homePath + "/Library/Mobile Documents/com~apple~CloudDocs"
        let system = ["/System", "/Library", "/Applications", "/usr", "/bin", "/sbin", homePath + "/Library", homePath + "/Applications"]
        if path != iCloud, !path.hasPrefix(iCloud + "/"), system.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) {
            return Refusal(reason: "That's a system folder. Hands off.")
        }
        if (try? url.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true {
            return Refusal(reason: "That's a whole drive. Open a folder inside it.")
        }

        var current = url
        // Home itself is not checked: a stray package.json there would block everything.
        while current.path != "/" && current.path != homePath {
            if (try? current.resourceValues(forKeys: [.isPackageKey]))?.isPackage == true {
                return Refusal(reason: "That's inside an app or document package.")
            }
            if let marker = projectMarker(in: current) {
                return Refusal(reason: "Code project detected (\(marker) in \(current.lastPathComponent)). Left untouched.")
            }
            current = current.deletingLastPathComponent()
        }
        return nil
    }

    /// Where a single item belongs, or nil if it should stay put.
    public static func category(for url: URL) -> Bucket? {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey])
        if url.lastPathComponent.hasPrefix(".") || values?.isSymbolicLink == true { return nil }
        let ext = url.pathExtension.lowercased()
        if partialDownloads.contains(ext) { return nil }
        if values?.isDirectory == true && values?.isPackage != true {
            return projectMarker(in: url) != nil ? .projects : nil
        }
        if ["app", "dmg", "pkg", "iso", "mpkg"].contains(ext) { return .installers }
        if ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz"].contains(ext) { return .archives }
        if ["pages", "numbers", "key", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "odt", "ods", "odp",
            "rtf", "rtfd", "txt", "md", "markdown", "pdf", "csv", "epub"].contains(ext) { return .docs }
        if ["ts", "tsx", "jsx", "js", "py", "rs", "go", "swift", "json", "yaml", "yml", "toml", "sh", "sql",
            "html", "css", "kt", "java", "rb", "php", "c", "h", "cpp", "ipynb", "vue", "env", "xml", "mmd", "mermaid"].contains(ext) { return .code }
        guard let type = UTType(filenameExtension: ext) else { return .misc }
        if type.conforms(to: .image) { return .images }
        if type.conforms(to: .movie) { return .videos }
        if type.conforms(to: .audio) { return .audio }
        if type.conforms(to: .sourceCode) || type.conforms(to: .script) { return .code }
        if type.conforms(to: .archive) { return .archives }
        if type.conforms(to: .text) { return .docs }
        return .misc
    }

    public static func plan(_ folder: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> [PlannedMove] {
        if let refusal = refusal(for: folder, home: home) { throw refusal }
        let items = try FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        ).sorted { $0.lastPathComponent < $1.lastPathComponent }

        let ours = Set(Bucket.allCases.map(\.rawValue))
        let candidates = items.filter { !ours.contains($0.lastPathComponent) }
        let extras = duplicates(among: candidates)

        return candidates.compactMap { url in
            guard let category = extras.contains(url) ? .duplicates : category(for: url),
                  category.rawValue != folder.lastPathComponent else { return nil }
            return PlannedMove(source: url, category: category)
        }
    }

    /// Files dropped by hand: each goes into a bucket folder next to where it already is.
    public static func planDrop(_ urls: [URL], home: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> [PlannedMove] {
        try urls.compactMap { url in
            let parent = url.deletingLastPathComponent()
            if let refusal = refusal(for: parent, home: home) { throw refusal }
            guard !Bucket.allCases.map(\.rawValue).contains(url.lastPathComponent),
                  let bucket = category(for: url), bucket.rawValue != parent.lastPathComponent else { return nil }
            return PlannedMove(source: url, category: bucket)
        }
    }

    /// Every copy except the one worth keeping. Only byte-identical files with the same extension count.
    static func duplicates(among urls: [URL]) -> Set<URL> {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .creationDateKey,
                                         .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]
        var bySize: [String: [(url: URL, created: Date)]] = [:]
        for url in urls {
            guard let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true,
                  let size = v.fileSize, size > 0,
                  !partialDownloads.contains(url.pathExtension.lowercased()) else { continue }
            // Reading an evicted iCloud file would trigger a download.
            if v.isUbiquitousItem == true && v.ubiquitousItemDownloadingStatus != .current { continue }
            bySize["\(size).\(url.pathExtension.lowercased())", default: []].append((url, v.creationDate ?? .distantFuture))
        }

        var extras: Set<URL> = []
        for group in bySize.values where group.count > 1 {
            var byHash: [String: [(url: URL, created: Date)]] = [:]
            for item in group {
                if let hash = sha256(item.url) { byHash[hash, default: []].append(item) }
            }
            for same in byHash.values where same.count > 1 {
                let ranked = same.sorted {
                    (looksCopied($0.url) ? 1 : 0, $0.created, $0.url.lastPathComponent)
                        < (looksCopied($1.url) ? 1 : 0, $1.created, $1.url.lastPathComponent)
                }
                extras.formUnion(ranked.dropFirst().map(\.url))
            }
        }
        return extras
    }

    static func looksCopied(_ url: URL) -> Bool {
        url.deletingPathExtension().lastPathComponent
            .range(of: #"( copy( \d+)?| \d+| ?\(\d+\))$"#, options: .regularExpression) != nil
    }

    static func sha256(_ url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        do {
            while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        } catch { return nil }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
