// SPDX-License-Identifier: GPL-3.0-only
// Shared file checks for preferences and local backups. Missing files are
// distinct from unreadable files and from intentional zero-byte markers.
import Foundation

enum StoredFile {
    static func readIfPresent(_ url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    /// Reject a corrupt or non-dictionary plist before any replacement is attempted.
    static func dictionary(_ data: Data, at url: URL) throws -> [String: Any] {
        let value = try PropertyListSerialization.propertyList(from: data, format: nil)
        guard let dictionary = value as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: url])
        }
        return dictionary
    }
}
