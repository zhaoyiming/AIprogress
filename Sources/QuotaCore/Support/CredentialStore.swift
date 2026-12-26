import Foundation
import Darwin
import Security

/// Shared Keychain for provisioned builds, protected local files for legacy builds.
public enum CredentialStore {
    typealias Entries = [String: [String: String]]

    // The app and its extension must share a provisioned access group.
    // Only the host imports legacy files. The widget is a reader.
    private static var sharedGroup: String? {
        guard let task = SecTaskCreateFromSelf(nil),
              let groups = SecTaskCopyValueForEntitlement(
                task, "keychain-access-groups" as CFString, nil) as? [String]
        else { return nil }
        return groups.first { $0.hasSuffix(".io.github.zhaoyiming.AIprogress.shared") }
    }

    private struct Vault {
        let group: String

        var query: [String: Any] {
            [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "io.github.zhaoyiming.AIprogress",
                kSecAttrAccount as String: "manual-providers-v1",
                kSecAttrAccessGroup as String: group,
                kSecUseDataProtectionKeychain as String: true,
            ]
        }

        func read() throws -> Entries? {
            var request = query
            request[kSecReturnData as String] = true
            request[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            let status = SecItemCopyMatching(request as CFDictionary, &result)
            if status == errSecItemNotFound { return nil }
            guard status == errSecSuccess, let data = result as? Data else {
                throw CredentialError.storageUnavailable
            }
            return try JSONDecoder().decode(Entries.self, from: data)
        }

        func write(_ entries: Entries, create: Bool) throws {
            let payload = try JSONEncoder().encode(entries)
            let attrs: [String: Any] = [
                kSecValueData as String: payload,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            ]
            let status: OSStatus
            if create {
                status = SecItemAdd(query.merging(attrs) { _, value in value } as CFDictionary, nil)
            } else {
                status = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
            }
            guard status == errSecSuccess else { throw CredentialError.storageUnavailable }
        }
    }

    static func migrate(
        sources: [URL], read: () throws -> Entries?, create: (Entries) throws -> Void
    ) throws -> Entries? {
        let existing = try read()
        let files = sources.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard let first = files.first else { return existing }
        let sourceData = try Data(contentsOf: first)
        let source = try JSONDecoder().decode(Entries.self, from: sourceData)
        // A different existing value must never be overwritten or silently deleted.
        for url in files.dropFirst() {
            let other = try JSONDecoder().decode(Entries.self, from: Data(contentsOf: url))
            guard other == source else { throw CredentialError.conflictingCopies }
        }
        if let existing {
            guard existing == source else { throw CredentialError.conflictingCopies }
        } else {
            try create(source)
        }
        guard try read() == source else { throw CredentialError.storageUnavailable }
        for url in files {
            guard try JSONDecoder().decode(Entries.self, from: Data(contentsOf: url)) == source else {
                throw CredentialError.conflictingCopies
            }
            try FileManager.default.removeItem(at: url)
        }
        return source
    }

    private static var marker: URL? {
        SharedStore.containerURL?.appendingPathComponent(".keychain-enabled")
    }

    private static func stored() throws -> Entries? {
        if let group = sharedGroup {
            let vault = Vault(group: group)
            if Bundle.main.bundleURL.pathExtension == "appex" { return try vault.read() }
            guard let marker, let fileURL else { throw CredentialError.storageUnavailable }
            if !FileManager.default.fileExists(atPath: marker.path) {
                try Data().write(to: marker, options: .atomic)
            }
            return try migrate(
                sources: [fileURL, legacyFileURL].compactMap { $0 }, read: vault.read,
                create: { try vault.write($0, create: true) })
        }
        guard let marker, !FileManager.default.fileExists(atPath: marker.path) else {
            throw CredentialError.storageUnavailable
        }
        let (entries, failed) = loadAll(from: fileURL, legacyURL: legacyFileURL)
        guard !failed else { throw CredentialError.storageUnavailable }
        return entries
    }


    private static let fileName = "credentials.json"

    private static var fileURL: URL? {
        SharedStore.containerURL?.appendingPathComponent(fileName)
    }

    /// 默认凭据文件路径（供测试访问）。
    public static var defaultCredentialFileURL: URL? {
        fileURL
    }

    /// 旧版本把凭据存在 Application Support 里，迁移过来，免得用户重填。
    private static var legacyFileURL: URL? {
        guard let base = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false)
        else { return nil }
        return base
            .appendingPathComponent("AIprogress", isDirectory: true)
            .appendingPathComponent(fileName)
    }

    /// 旧版文件读取入口，供兼容模式与测试使用。
    /// 返回 (credentials, loadFailed)：loadFailed 表示文件读失败或解析失败，调用方据此区分「真的没凭据」和「读不出来」。
    static func loadAll(from fileURL: URL?, legacyURL: URL?) -> (credentials: [String: [String: String]], loadFailed: Bool) {
        if let fileURL,
           let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([String: [String: String]].self, from: data)
        {
            return (decoded, false)
        }
        // 共享容器里还没有（或读不出来），看看旧位置有没有，有就搬过来。
        guard let legacyURL,
              let data = try? Data(contentsOf: legacyURL),
              let decoded = try? JSONDecoder().decode([String: [String: String]].self, from: data)
        else {
            // 两个位置都读不出来：如果 fileURL 存在（文件存在但解析失败），算 loadFailed；
            // 如果 fileURL 不存在，算「真的没凭据」。
            let fileExists = fileURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            return ([:], fileExists)
        }
        // 只有新位置写成功才删旧文件，避免共享目录不可写时永久丢凭据。
        do {
            try persist(decoded, to: fileURL)
            try? FileManager.default.removeItem(at: legacyURL)
        } catch {
            // 本进程仍可用内存里这份；下次启动还会再尝试迁移。
        }
        return (decoded, false)
    }

    static func persist(_ all: [String: [String: String]], to fileURL: URL?) throws {
        guard let fileURL else {
            throw CredentialError.storageUnavailable
        }
        let data = try JSONEncoder().encode(all)
        // 部分 macOS 版本拒绝 Foundation 在创建临时文件时指定数据保护。
        // 用同目录的 0600 文件暂存，写完后原子替换，失败时保留原凭据。
        var template = fileURL.deletingLastPathComponent()
            .appendingPathComponent(".mqb-XXXXXX").path.utf8CString
        let fd = template.withUnsafeMutableBufferPointer { mkstemp($0.baseAddress!) }
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let temporary = URL(fileURLWithPath: String(cString: Array(template)))
        defer {
            close(fd)
            try? FileManager.default.removeItem(at: temporary)
        }
        try data.write(to: temporary, options: .completeFileProtection)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
        guard rename(temporary.path, fileURL.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    public static func loadCredential(for providerID: ProviderID) -> ProviderCredential {
        loadAllCredentials()[providerID.rawValue] ?? ProviderCredential()
    }

    static func loadCredential(
        for providerID: ProviderID,
        from fileURL: URL?,
        legacyURL: URL?
    ) -> ProviderCredential {
        let (credentials, _) = loadAll(from: fileURL, legacyURL: legacyURL)
        return ProviderCredential(credentials[providerID.rawValue] ?? [:])
    }

    /// 一次性读出全部来源的凭据。
    ///
    /// 「检查哪些来源已配置」的调用点（小组件渲染、凭据发布、启动合并）原先按来源逐个
    /// 调 `loadCredential`，同一个 JSON 文件被重复读 N 次。这里只做一次磁盘 IO。
    static func loadAllCredentials() -> [String: ProviderCredential] {
        loadAllCredentialsWithStatus().credentials
    }

    /// 默认路径 + 读取状态。发布逻辑需要区分「读失败」和「真的没凭据」。
    static func loadAllCredentialsWithStatus() -> (credentials: [String: ProviderCredential], loadFailed: Bool) {
        do {
            let entries = try stored() ?? [:]
            return (entries.mapValues(ProviderCredential.init), false)
        } catch {
            return ([:], true)
        }
    }

    static func loadAllCredentials(
        from fileURL: URL?,
        legacyURL: URL?
    ) -> (credentials: [String: ProviderCredential], loadFailed: Bool) {
        let (raw, loadFailed) = loadAll(from: fileURL, legacyURL: legacyURL)
        return (raw.mapValues(ProviderCredential.init), loadFailed)
    }

    public static func save(_ credential: ProviderCredential, for providerID: ProviderID) throws {
        let current = try stored()
        var updated = current ?? [:]
        let values = credential.allValues
        updated[providerID.rawValue] = values.isEmpty ? nil : values
        guard updated != (current ?? [:]) else { return }
        if let group = sharedGroup {
            try Vault(group: group).write(updated, create: current == nil)
        } else {
            try persist(updated, to: fileURL)
        }
    }

    static func save(
        _ credential: ProviderCredential,
        for providerID: ProviderID,
        to fileURL: URL?,
        legacyURL: URL?
    ) throws {
        let (allRaw, _) = loadAll(from: fileURL, legacyURL: legacyURL)
        var all = allRaw
        let values = credential.allValues
        if values.isEmpty {
            all.removeValue(forKey: providerID.rawValue)
        } else {
            all[providerID.rawValue] = values
        }
        try persist(all, to: fileURL)
    }

    public static func delete(for providerID: ProviderID) {
        try? save(ProviderCredential(), for: providerID)
    }

    static func delete(for providerID: ProviderID, from fileURL: URL?, legacyURL: URL?) {
        let (allRaw, _) = loadAll(from: fileURL, legacyURL: legacyURL)
        var all = allRaw
        all.removeValue(forKey: providerID.rawValue)
        try? persist(all, to: fileURL)
    }

    public enum CredentialError: LocalizedError {
        case storageUnavailable\n        case conflictingCopies

        public var errorDescription: String? {
            switch self {
            case .storageUnavailable: return "无法访问凭据。请检查钥匙串共享设置和本地目录权限。"
            case .conflictingCopies: return "凭据副本存在差异。请先核对，所有副本均已保留。"
            }
        }
    }
}
