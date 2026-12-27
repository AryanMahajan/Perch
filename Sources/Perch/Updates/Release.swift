import Foundation

/// A published version of Perch, as described by GitHub.
nonisolated struct Release: Equatable, Sendable {
    let version: String
    let page: URL
    let download: URL
    /// Lowercase hexadecimal SHA-256 of the disk image.
    let checksum: String

    static let latestURL = URL(string: "https://api.github.com/repos/AryanMahajan/Perch/releases/latest")!
    static let downloadsPage = URL(string: "https://github.com/AryanMahajan/Perch/releases/latest")!
    private static let downloadPrefix = "https://github.com/AryanMahajan/Perch/releases/download/"

    private struct Response: Decodable {
        struct Asset: Decodable {
            let name: String
            let digest: String?
            let browser_download_url: URL
        }
        let tag_name: String
        let html_url: URL
        let assets: [Asset]
    }

    /// Nil unless there's a disk image from this project with a checksum.
    init?(json: Data) {
        guard let response = try? JSONDecoder().decode(Response.self, from: json), response.tag_name.hasPrefix("v") else { return nil }
        let version = String(response.tag_name.dropFirst())
        guard version.wholeMatch(of: /\d+(\.\d+)*/) != nil,
              let asset = response.assets.first(where: { $0.name == "Perch-\(version).dmg" }),
              asset.browser_download_url.absoluteString.hasPrefix(Self.downloadPrefix),
              response.html_url.scheme == "https", response.html_url.host() == "github.com",
              let digest = asset.digest, digest.hasPrefix("sha256:") else { return nil }
        self.version = version
        page = response.html_url
        download = asset.browser_download_url
        checksum = digest.dropFirst("sha256:".count).lowercased()
    }

    func isNewer(than current: String) -> Bool { version.compare(current, options: .numeric) == .orderedDescending }
}
