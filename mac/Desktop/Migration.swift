import Foundation
import Security
import CryptoKit

enum LibraryMigration {
    static let service = "com.stillthinking.desktop"
    static let previousService = "com.zhiduo.desktop"
    static let host = "com.stillthinking.edge"
    static let previousHost = "com.zhiduo.edge"

    private static func query(_ service: String) -> Object {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "journal-v1"]
    }

    private static func readKey(_ service: String) throws -> Data? {
        var request = query(service)
        request[kSecReturnData as String] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data, data.count == 32 else {
            throw Failure.unavailable
        }
        return data
    }

    private static func addKey(_ key: Data) throws {
        var item = query(service)
        item[kSecValueData as String] = key
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw Failure.unavailable }
    }

    static func open() throws {
        let defaults = UserDefaults.standard
        try prepare(at: support, read: readKey, save: addKey) {
            let name = "selectedNativeApps"
            if defaults.object(forKey: name) == nil,
               let previous = defaults.persistentDomain(forName: previousService)?[name] as? Data {
                defaults.set(previous, forKey: name)
            }
        }
    }

    // Reuse the encrypted file, including its signing identity, tombstones and
    // SQLite sidecars. Never merge two libraries or replace an existing key.
    static func prepare(at root: URL, read: (String) throws -> Data?,
                        save: (Data) throws -> Void, preferences: () -> Void) throws {
        let fm = FileManager.default
        let old = root.appendingPathComponent("Zhiduo")
        let current = root.appendingPathComponent("StillThinking")
        let migrating = fm.fileExists(atPath: old.path)
        let exists = fm.fileExists(atPath: current.path)
        guard !migrating || !exists else { throw Failure.conflictingLibraries }
        let source = migrating ? old : current
        let file = source.appendingPathComponent("journal.sqlite")
        if migrating || exists {
            guard try fm.attributesOfItem(atPath: source.path)[.type] as? FileAttributeType == .typeDirectory else {
                throw Failure.unavailable
            }
        }
        let hasJournal = fm.fileExists(atPath: file.path)
        if hasJournal {
            let info = try fm.attributesOfItem(atPath: file.path)
            guard info[.type] as? FileAttributeType == .typeRegular,
                  (info[.size] as? NSNumber)?.intValue ?? 0 > 0 else { throw Failure.unavailable }
        } else if migrating || exists {
            // A partial upgrade must never silently become an empty library.
            guard !migrating, try fm.contentsOfDirectory(atPath: source.path).isEmpty else {
                throw Failure.unavailable
            }
        }

        let stored = try read(service)
        let key: Data
        if let stored { key = stored }
        else if migrating, let legacy = try read(previousService) { key = legacy }
        else if !hasJournal { key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
        else { throw Failure.unavailable }
        guard key.count == 32 else { throw Failure.unavailable }
        let hex = key.map { String(format: "%02x", $0) }.joined()
        if migrating {
            _ = try invoke(["op":"check-library", "dir":old.path, "key":hex])
        }
        if stored == nil {
            try save(key)
            guard try read(service) == key else { throw Failure.unavailable }
        }
        if migrating {
            preferences()
            // Same parent, no overwrite. If interrupted before this rename, the
            // next run verifies the new Keychain entry against the original file.
            try fm.moveItem(at: old, to: current)
        } else if !exists {
            try fm.createDirectory(at: current, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions:0o700])
        }
        try fm.setAttributes([.posixPermissions:0o700], ofItemAtPath: current.path)
        _ = try invoke(["op":"start", "dir":current.path, "key":hex])
    }
}
