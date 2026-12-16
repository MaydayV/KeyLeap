import KeyLeapCore
import Foundation

struct PersistenceSnapshot {
    let settings: AppSettings
    let records: [ClipboardRecord]
    let todos: [TodoItem]
    let qrCodes: [QRCodeRecord]
    let usage: HistoryUsage
    let loadState: PersistenceLoadState
    let backendMessage: String?
    let hasExistingSettings: Bool
    let hasPersistedSettingsGuidance: Bool

    init(
        settings: AppSettings,
        records: [ClipboardRecord],
        todos: [TodoItem],
        qrCodes: [QRCodeRecord],
        usage: HistoryUsage,
        loadState: PersistenceLoadState,
        backendMessage: String?,
        hasExistingSettings: Bool = false,
        hasPersistedSettingsGuidance: Bool = false
    ) {
        self.settings = settings
        self.records = records
        self.todos = todos
        self.qrCodes = qrCodes
        self.usage = usage
        self.loadState = loadState
        self.backendMessage = backendMessage
        self.hasExistingSettings = hasExistingSettings
        self.hasPersistedSettingsGuidance = hasPersistedSettingsGuidance
    }
}

/// Manages the single SQLite WAL writer connection alongside a bounded pool of read-only
/// connections so search, preview, and usage queries never stall behind writes.
final class DatabasePersistenceCoordinator: @unchecked Sendable {
    private let writeQueue = DispatchQueue(label: AppIdentity.identifier("persistence.write"))
    private let readQueue = DispatchQueue(
        label: AppIdentity.identifier("persistence.read"),
        attributes: .concurrent
    )
    private let databaseURL: URL
    private let sqliteURL: URL
    private var store: SQLiteDatabaseStore?
    private let poolLock = NSLock()
    private var readPool: SQLiteReadPool?
    private var lastSavedSettingsGeneration: UInt64 = 0
    private var backupWorkItem: DispatchWorkItem?
    private let backupScheduleLock = NSLock()
    private let resolvedImagesPrefix: String
    private let resolvedQRCodesPrefix: String

    init(databaseURL: URL, sqliteURL: URL? = nil) {
        self.databaseURL = databaseURL
        self.sqliteURL = sqliteURL ?? databaseURL.deletingPathExtension().appendingPathExtension("sqlite3")
        let imgRoot = AppPaths.imagesDirectory.standardizedFileURL.resolvingSymlinksInPath().path
        self.resolvedImagesPrefix = imgRoot.hasSuffix("/") ? imgRoot : imgRoot + "/"
        let qrRoot = AppPaths.qrCodesDirectory.standardizedFileURL.resolvingSymlinksInPath().path
        self.resolvedQRCodesPrefix = qrRoot.hasSuffix("/") ? qrRoot : qrRoot + "/"
    }

    func load() -> PersistenceSnapshot {
        writeQueue.sync {
            do {
                return try openSQLiteAndLoad()
            } catch {
                closeConnectionsOnWriteQueue()
                return PersistenceSnapshot(
                    settings: AppSettings(),
                    records: [],
                    todos: [],
                    qrCodes: [],
                    usage: HistoryUsage(),
                    loadState: .corrupt(error.localizedDescription),
                    backendMessage: error.localizedDescription
                )
            }
        }
    }

    func fetchHistoryPage(_ query: HistoryQuery) async throws -> HistoryPage {
        let cancellation = PersistenceCancellationToken()
        return try await withTaskCancellationHandler {
            try await withReadStoreAsync { [self, cancellation] readStore in
                guard !cancellation.isCancelled else { throw CancellationError() }
                var page = try readStore.fetchHistoryPage(
                    query,
                    isCancelled: { cancellation.isCancelled }
                )
                page.records = page.records.map(resolveSQLiteRecordPaths)
                return page
            }
        } onCancel: {
            cancellation.cancel()
        }
    }

    func ensureBackupIfNeededAsync() async {
        do {
            try await onWriteQueue { [self] in
                guard let store else { return }
                try store.ensureBackupIfNeeded()
            }
        } catch {
            DiagnosticLogger.warn(.persist, "SQLite backup check failed: \(error.localizedDescription)")
        }
    }

    private func schedulePeriodicBackupIfNeededOnWriteQueue() {
        guard let store, store.needsPeriodicBackup else { return }
        backupScheduleLock.lock()
        guard backupWorkItem == nil else {
            backupScheduleLock.unlock()
            return
        }
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.backupScheduleLock.lock()
            self.backupWorkItem = nil
            self.backupScheduleLock.unlock()
            guard let store = self.store, store.needsPeriodicBackup else { return }
            try? store.makeBackup()
        }
        backupWorkItem = item
        backupScheduleLock.unlock()
        writeQueue.asyncAfter(deadline: .now() + 3.0, execute: item)
    }

    func fetchUsage() async throws -> HistoryUsage {
        try await withReadStoreAsync { readStore in
            try readStore.fetchUsage()
        }
    }

    func saveSettings(_ settings: AppSettings, generation: UInt64 = 0) throws {
        try writeQueue.sync {
            try saveSettingsOnWriteQueue(settings, generation: generation)
        }
    }

    func saveSettingsAsync(_ settings: AppSettings, generation: UInt64 = 0) async throws {
        try await onWriteQueue { [self] in
            try saveSettingsOnWriteQueue(settings, generation: generation)
        }
    }

    private func saveSettingsOnWriteQueue(_ settings: AppSettings, generation: UInt64) throws {
        if generation > 0 {
            guard generation >= lastSavedSettingsGeneration else { return }
            lastSavedSettingsGeneration = generation
        }
        try requireStore().saveSettings(normalizedSettingsForSQLite(settings))
    }

    func upsertRecord(
        _ record: ClipboardRecord,
        limits: ClipboardHistoryLimits,
        addingToGroup groupID: UUID? = nil
    ) async throws -> SQLiteDatabaseStore.RecordUpsertResult {
        try await onWriteQueue { [self] in
            var stored = record
            if let path = record.imagePath {
                stored.imagePath = normalizeManagedPath(path, under: AppPaths.imagesDirectory)
            }
            var result = try requireStore().upsertRecordReturningResult(stored, limits: limits, addingToGroup: groupID)
            result.record = resolveSQLiteRecordPaths(result.record)
            result.persistedRecord = result.persistedRecord.map(resolveSQLiteRecordPaths)
            schedulePeriodicBackupIfNeededOnWriteQueue()
            return result
        }
    }

    /// Reads one record synchronously on the WAL reader pool (e.g. pin context menu).
    func fetchRecord(id: UUID) -> ClipboardRecord? {
        try? withReadStoreSync { [self] readStore in
            try readStore.fetchRecord(id: id).map(resolveSQLiteRecordPaths)
        }
    }

    func fetchRecordAsync(id: UUID) async -> ClipboardRecord? {
        try? await withReadStoreAsync { [self] readStore in
            try readStore.fetchRecord(id: id).map(resolveSQLiteRecordPaths)
        }
    }

    func updateLastUsedAsync(id: UUID, date: Date) async throws {
        try await onWriteQueue { [self] in
            try requireStore().updateLastUsed(id: id, date: date)
        }
    }

    func fetchUnindexedImageRecords(limit: Int) async throws -> [ClipboardRecord] {
        try await withReadStoreAsync { [self] readStore in
            try readStore.fetchUnindexedImageRecords(limit: limit).map(resolveSQLiteRecordPaths)
        }
    }

    func updateImageOCRText(id: UUID, ocrText: String?, indexedAt: Date) async throws {
        try await onWriteQueue { [self] in
            try requireStore().updateImageOCRText(id: id, ocrText: ocrText, indexedAt: indexedAt)
        }
    }

    func updateImageOCRTextBatch(
        _ updates: [(id: UUID, ocrText: String?, indexedAt: Date)]
    ) async throws {
        try await onWriteQueue { [self] in
            try requireStore().updateImageOCRTextBatch(updates)
        }
    }

    func setFavorite(id: UUID, date: Date?) async throws {
        try await onWriteQueue { [self] in
            try requireStore().setFavorite(id: id, date: date)
        }
    }

    func deleteRecord(id: UUID) throws {
        try writeQueue.sync {
            try requireStore().deleteRecord(id: id)
        }
    }

    @discardableResult
    func deleteRecords(ids: [UUID]) throws -> Int {
        try writeQueue.sync {
            try requireStore().deleteRecords(ids: ids)
        }
    }

    @discardableResult
    func deleteRecords(ids: [UUID]) async throws -> Int {
        try await onWriteQueue { [self] in
            try requireStore().deleteRecords(ids: ids)
        }
    }

    func deleteRecords(_ deletion: HistoryDeletion) async throws -> Int {
        try await onWriteQueue { [self] in
            try requireStore().deleteRecords(deletion)
        }
    }

    func deletionCount(_ deletion: HistoryDeletion) async throws -> Int {
        try await withReadStoreAsync { readStore in
            try readStore.deletionCount(deletion)
        }
    }

    // MARK: - Groups

    func fetchGroups() async throws -> (groups: [ClipboardGroupSummary], membership: [UUID: [UUID]]) {
        try await withReadStoreAsync { [self] readStore in
            let groups = try readStore.fetchGroups().map { summary in
                var summary = summary
                summary.previewRecords = summary.previewRecords.map(resolveSQLiteRecordPaths)
                return summary
            }
            return (groups, try readStore.fetchGroupMembershipIndex())
        }
    }

    func fetchGroupMembers(groupID: UUID, limit: Int) async throws -> [ClipboardRecord] {
        try await withReadStoreAsync { [self] readStore in
            try readStore.fetchGroupMembers(groupID: groupID, limit: limit).map(resolveSQLiteRecordPaths)
        }
    }

    func fetchAllGroupMembers(groupID: UUID) async throws -> [ClipboardRecord] {
        try await withReadStoreAsync { [self] readStore in
            try readStore.fetchAllGroupMembers(groupID: groupID).map(resolveSQLiteRecordPaths)
        }
    }

    func createGroup(_ group: ClipboardGroup, recordIDs: [UUID]) async throws {
        try await onWriteQueue { [self] in
            try requireStore().createGroup(group, recordIDs: recordIDs)
        }
    }

    func updateGroup(id: UUID, name: String?, colorIndex: Int?) async throws {
        try await onWriteQueue { [self] in
            try requireStore().updateGroup(id: id, name: name, colorIndex: colorIndex)
        }
    }

    func deleteGroup(id: UUID) async throws {
        try await onWriteQueue { [self] in
            try requireStore().deleteGroup(id: id)
        }
    }

    func setGroupMembership(recordIDs: [UUID], groupID: UUID, isMember: Bool) async throws {
        try await onWriteQueue { [self] in
            try requireStore().setGroupMembership(recordIDs: recordIDs, groupID: groupID, isMember: isMember)
        }
    }

    func saveTodo(_ todo: TodoItem) throws {
        try writeQueue.sync {
            try requireStore().saveTodo(todo)
        }
    }

    func deleteTodo(id: UUID) throws {
        try writeQueue.sync {
            try requireStore().deleteTodo(id: id)
        }
    }

    @discardableResult
    func deleteCompletedTodos() throws -> Int {
        try writeQueue.sync {
            try requireStore().deleteCompletedTodos()
        }
    }

    @discardableResult
    func deleteTodos(ids: [UUID]) throws -> Int {
        try writeQueue.sync {
            try requireStore().deleteTodos(ids: ids)
        }
    }

    func saveQRCode(_ qrCode: QRCodeRecord) throws {
        try writeQueue.sync {
            try requireStore().saveQRCode(normalizedQRCodeForSQLite(qrCode))
        }
    }

    func deleteQRCode(id: UUID) throws {
        try writeQueue.sync {
            try requireStore().deleteQRCode(id: id)
        }
    }

    func isImagePathReferenced(_ path: String, excluding id: UUID? = nil) throws -> Bool {
        try withReadStoreSync { readStore in
            try readStore.isImagePathReferenced(path, excluding: id)
        }
    }

    func referencedManagedResourcePaths() throws -> (images: Set<String>, qrCodes: Set<String>) {
        try withReadStoreSync { [self] readStore in
            var imagePaths = Set(
                try readStore.referencedImagePaths().map {
                    canonicalManagedPath($0, under: AppPaths.imagesDirectory)
                }
            )
            if let collageBg = try? readStore.loadSettings().collageStyle.backgroundImagePath,
               !collageBg.isEmpty {
                let resolved = resolveStoredPath(collageBg, under: AppPaths.imagesDirectory)
                if managedURL(for: resolved, under: AppPaths.imagesDirectory) != nil {
                    imagePaths.insert(canonicalManagedPath(collageBg, under: AppPaths.imagesDirectory))
                }
            }
            let qrPaths = Set(
                try readStore.referencedQRCodePaths().map {
                    canonicalManagedPath($0, under: AppPaths.qrCodesDirectory)
                }
            )
            return (imagePaths, qrPaths)
        }
    }

    func previewCleanup(limits: ClipboardHistoryLimits) async throws -> HistoryCleanupPreview {
        try await withReadStoreAsync { readStore in
            try readStore.previewCleanup(for: limits)
        }
    }

    func applyHistoryLimits(
        _ settings: AppSettings,
        expectedRevision: Int64?
    ) async throws -> HistoryCleanupPreview {
        try await onWriteQueue { [self] in
            try requireStore().applyHistoryLimits(
                normalizedSettingsForSQLite(settings),
                expectedRevision: expectedRevision
            )
        }
    }

    func enforceBudgets(limits: ClipboardHistoryLimits) async throws -> HistoryCleanupPreview {
        try await onWriteQueue { [self] in
            try requireStore().enforceBudgets(limits: limits)
        }
    }

    func incrementDailyUsageAsync(day: String, kind: DailyUsageEventKind, delta: Int = 1) async throws {
        try await onWriteQueue { [self] in
            try requireStore().incrementDailyUsage(day: day, kind: kind, delta: delta)
        }
    }

    func loadDailyUsageStatsAsync(sinceDay: String) async throws -> [DailyUsageRecord] {
        try await onWriteQueue { [self] in
            let store = try requireStore()
            try store.backfillDailyUsageFromClipboardIfEmpty()
            return try store.fetchDailyUsageStats(sinceDay: sinceDay)
        }
    }

    func resetDailyUsageStatsAsync() async throws {
        try await onWriteQueue { [self] in
            try requireStore().resetDailyUsageStats()
        }
    }

    func makeBackup() throws {
        try writeQueue.sync {
            try requireStore().makeBackup()
        }
    }

    func forceClose() {
        writeQueue.sync {
            closeConnectionsOnWriteQueue()
        }
    }

    // MARK: - Setup & Recovery

    private func currentReadPool() -> SQLiteReadPool? {
        poolLock.lock()
        defer { poolLock.unlock() }
        return readPool
    }

    private func setReadPool(_ pool: SQLiteReadPool?) -> SQLiteReadPool? {
        poolLock.lock()
        let previous = readPool
        readPool = pool
        poolLock.unlock()
        return previous
    }

    private func closeConnectionsOnWriteQueue() {
        backupScheduleLock.lock()
        backupWorkItem?.cancel()
        backupWorkItem = nil
        backupScheduleLock.unlock()
        setReadPool(nil)?.closeAll()
        store?.close()
        store = nil
    }

    private func requireStore() throws -> SQLiteDatabaseStore {
        guard let store else {
            throw SQLiteDatabaseError.openFailed(L("持久化尚未初始化", "Persistence is not initialized"))
        }
        return store
    }

    private func openSQLiteAndLoad() throws -> PersistenceSnapshot {
        let fm = FileManager.default
        let backupURL = sqliteURL.deletingPathExtension().appendingPathExtension("sqlite3.bak")
        let hasPrimary = fm.fileExists(atPath: sqliteURL.path)
        let hasBackup = fm.fileExists(atPath: backupURL.path)

        if hasPrimary || hasBackup {
            if hasPrimary {
                let candidate = makeSQLiteStore(at: sqliteURL)
                do {
                    try candidate.open()
                    try candidate.quickCheck()
                    return try finishLoading(store: candidate, state: .loaded, message: nil)
                } catch {
                    candidate.close()
                    if (try? recoverSQLiteFromBackup()) == true {
                        let recovered = makeSQLiteStore(at: sqliteURL)
                        do {
                            try recovered.open()
                            try recovered.integrityCheck()
                            return try finishLoading(
                                store: recovered,
                                state: .recoveredFromBackup,
                                message: L("SQLite 主库异常，已从备份恢复。", "Primary SQLite database was corrupted and restored from backup.")
                            )
                        } catch {
                            recovered.close()
                            quarantineSQLiteArtifacts()
                            throw error
                        }
                    }
                    quarantineSQLiteArtifacts()
                    throw error
                }
            } else if (try? recoverSQLiteFromBackup()) == true {
                let recovered = makeSQLiteStore(at: sqliteURL)
                do {
                    try recovered.open()
                    try recovered.integrityCheck()
                    return try finishLoading(
                        store: recovered,
                        state: .recoveredFromBackup,
                        message: L("SQLite 主库缺失，已从备份恢复。", "Primary SQLite database was missing and restored from backup.")
                    )
                } catch {
                    recovered.close()
                    quarantineSQLiteArtifacts()
                    throw error
                }
            } else {
                quarantineSQLiteArtifacts()
                throw SQLiteDatabaseError.openFailed(L("SQLite 数据库和备份均无法恢复。", "Both SQLite database and backup could not be recovered."))
            }
        }

        // One-time import when a legacy database.json exists without SQLite. No runtime JSON fallback.
        if fm.fileExists(atPath: databaseURL.path) {
            return try migrateLegacyJSONIfPresent()
        }

        // Clean first launch: initialize SQLite directly.
        let freshStore = makeSQLiteStore(at: sqliteURL)
        do {
            try freshStore.open()
            return try finishLoading(store: freshStore, state: .loaded, message: nil)
        } catch {
            freshStore.close()
            throw error
        }
    }

    private func finishLoading(
        store: SQLiteDatabaseStore,
        state: PersistenceLoadState,
        message: String?
    ) throws -> PersistenceSnapshot {
        self.store = store
        setReadPool(
            SQLiteReadPool(
                sqliteURL: sqliteURL,
                imageDirectory: AppPaths.imagesDirectory,
                qrCodeDirectory: AppPaths.qrCodesDirectory
            )
        )?.closeAll()
        let loaded = try store.load(page: HistoryQuery(limit: AppState.historyPageSize))
        return PersistenceSnapshot(
            settings: resolveSQLiteSettings(loaded.settings),
            records: loaded.historyPage.records.map(resolveSQLiteRecordPaths),
            todos: loaded.todos,
            qrCodes: loaded.qrCodes.map(resolveSQLiteQRCodePaths),
            usage: loaded.usage,
            loadState: state,
            backendMessage: message,
            hasExistingSettings: loaded.hasExistingSettings,
            hasPersistedSettingsGuidance: loaded.hasPersistedSettingsGuidance
        )
    }

    private func migrateLegacyJSONIfPresent() throws -> PersistenceSnapshot {
        let legacyStore = JSONDatabaseStore(databaseURL: databaseURL)
        let jsonResult = legacyStore.loadRecoveringFromBackup()
        guard let database = jsonResult.database else {
            throw SQLiteDatabaseError.migrationVerificationFailed(
                L("遗留 JSON 数据库损坏，无法迁移到 SQLite。", "Legacy JSON database is corrupted and could not be migrated to SQLite.")
            )
        }
        var databaseForMigration = database
        normalizeManagedPathsForSQLite(in: &databaseForMigration)

        let temporaryURL = sqliteURL.appendingPathExtension("migrating-\(UUID().uuidString)")
        let temporaryStore = makeSQLiteStore(at: temporaryURL)
        let temporaryBackupURL = temporaryStore.backupURL
        do {
            try temporaryStore.open()
            let report = try temporaryStore.performMigration(from: databaseForMigration)
            guard report.recordCount == databaseForMigration.records.count,
                  report.todoCount == databaseForMigration.todos.count,
                  report.qrCodeCount == databaseForMigration.qrCodes.count,
                  report.sourceRecordIDs == Set(databaseForMigration.records.map(\.id)) else {
                throw SQLiteDatabaseError.migrationVerificationFailed(L("源记录 ID 校验不一致", "Source record IDs do not match"))
            }
            try temporaryStore.makeBackup()
            temporaryStore.close()
            try installMigratedSQLite(from: temporaryURL)
            let finalBackupURL = sqliteURL.deletingPathExtension().appendingPathExtension("sqlite3.bak")
            if FileManager.default.fileExists(atPath: finalBackupURL.path) {
                try FileManager.default.removeItem(at: finalBackupURL)
            }
            if FileManager.default.fileExists(atPath: temporaryBackupURL.path) {
                try FileManager.default.moveItem(at: temporaryBackupURL, to: finalBackupURL)
                try setOwnerOnlyPermissions(at: finalBackupURL)
            }
            let fm = FileManager.default
            for url in [databaseURL, legacyStore.backupURL] where fm.fileExists(atPath: url.path) {
                try? fm.setAttributes([.posixPermissions: 0o400], ofItemAtPath: url.path)
            }
        } catch {
            temporaryStore.close()
            removeSQLiteArtifacts(at: temporaryURL)
            removeSQLiteArtifacts(at: sqliteURL)
            throw error
        }

        let imported = makeSQLiteStore(at: sqliteURL)
        try imported.open()
        return try finishLoading(
            store: imported,
            state: .loaded,
            message: L("历史数据已迁移至新版 SQLite 存储。", "History migrated to modernized SQLite storage.")
        )
    }

    private func makeSQLiteStore(at url: URL) -> SQLiteDatabaseStore {
        SQLiteDatabaseStore(
            databaseURL: url,
            imageDirectory: AppPaths.imagesDirectory,
            qrCodeDirectory: AppPaths.qrCodesDirectory,
            thumbnailsDirectory: AppPaths.thumbnailsDirectory
        )
    }

    private func installMigratedSQLite(from temporaryURL: URL) throws {
        if FileManager.default.fileExists(atPath: sqliteURL.path) {
            try FileManager.default.removeItem(at: sqliteURL)
        }
        try FileManager.default.moveItem(at: temporaryURL, to: sqliteURL)
        try setOwnerOnlyPermissions(at: sqliteURL)
    }

    private func recoverSQLiteFromBackup() throws -> Bool {
        let fm = FileManager.default
        let backup = sqliteURL.deletingPathExtension().appendingPathExtension("sqlite3.bak")
        guard fm.fileExists(atPath: backup.path) else { return false }
        let validationURL = sqliteURL.appendingPathExtension("backup-check-\(UUID().uuidString)")
        do {
            try fm.copyItem(at: backup, to: validationURL)
            let validator = makeSQLiteStore(at: validationURL)
            try validator.open()
            try validator.integrityCheck()
            validator.close()
            removeSQLiteArtifacts(at: validationURL)
        } catch {
            removeSQLiteArtifacts(at: validationURL)
            return false
        }
        let stamp = Int(Date().timeIntervalSince1970 * 1_000)
        let corrupt = sqliteURL.deletingPathExtension().appendingPathExtension("\(stamp).corrupt.sqlite3")
        if fm.fileExists(atPath: sqliteURL.path) { try? fm.moveItem(at: sqliteURL, to: corrupt) }
        for suffix in ["-wal", "-shm"] {
            let sidecar = URL(fileURLWithPath: sqliteURL.path + suffix)
            if fm.fileExists(atPath: sidecar.path) {
                try? fm.moveItem(at: sidecar, to: URL(fileURLWithPath: corrupt.path + suffix))
            }
        }
        try fm.copyItem(at: backup, to: sqliteURL)
        return true
    }

    private func quarantineSQLiteArtifacts() {
        let fm = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970 * 1_000)
        let quarantined = sqliteURL.deletingPathExtension()
            .appendingPathExtension("\(stamp)-\(UUID().uuidString).corrupt.sqlite3")
        for suffix in ["", "-wal", "-shm"] {
            let source = suffix.isEmpty ? sqliteURL : URL(fileURLWithPath: sqliteURL.path + suffix)
            guard fm.fileExists(atPath: source.path) else { continue }
            let destination = suffix.isEmpty ? quarantined : URL(fileURLWithPath: quarantined.path + suffix)
            try? fm.moveItem(at: source, to: destination)
        }
    }

    private func removeSQLiteArtifacts(at url: URL) {
        let fm = FileManager.default
        let backup = url.appendingPathExtension("bak")
        for candidate in [
            url,
            URL(fileURLWithPath: url.path + "-wal"),
            URL(fileURLWithPath: url.path + "-shm"),
            backup
        ] {
            try? fm.removeItem(at: candidate)
        }
    }

    private func normalizeManagedPathsForSQLite(in database: inout PersistentDatabase) {
        for index in database.records.indices {
            if let path = database.records[index].imagePath {
                database.records[index].imagePath = normalizeManagedPath(path, under: AppPaths.imagesDirectory)
            }
        }
        for index in database.qrCodes.indices {
            database.qrCodes[index].imagePath = normalizeManagedPath(
                database.qrCodes[index].imagePath,
                under: AppPaths.qrCodesDirectory
            )
        }
        if let path = database.settings.collageStyle.backgroundImagePath {
            database.settings.collageStyle.backgroundImagePath = normalizeManagedPath(
                path,
                under: AppPaths.imagesDirectory
            )
        }
    }

    private func normalizeManagedPath(_ path: String, under root: URL) -> String {
        guard let managed = managedURL(for: resolveStoredPath(path, under: root), under: root) else {
            return path
        }
        return managed.lastPathComponent
    }

    private func resolvedRootPrefix(for root: URL) -> String {
        if root == AppPaths.imagesDirectory { return resolvedImagesPrefix }
        if root == AppPaths.qrCodesDirectory { return resolvedQRCodesPrefix }
        let path = root.standardizedFileURL.resolvingSymlinksInPath().path
        return path.hasSuffix("/") ? path : path + "/"
    }

    private func managedURL(for path: String, under root: URL) -> URL? {
        let prefix = resolvedRootPrefix(for: root)
        let resolvedFile = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        guard resolvedFile.path.hasPrefix(prefix) else { return nil }
        return resolvedFile
    }

    private func setOwnerOnlyPermissions(at url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private func resolveStoredPath(_ path: String, under root: URL) -> String {
        if (path as NSString).isAbsolutePath { return path }
        return root.appendingPathComponent(path).path
    }

    private func canonicalManagedPath(_ path: String, under root: URL) -> String {
        URL(fileURLWithPath: resolveStoredPath(path, under: root))
            .standardizedFileURL
            .resolvingSymlinksInPath()
            .path
    }

    private func resolveSQLiteRecordPaths(_ record: ClipboardRecord) -> ClipboardRecord {
        var resolved = record
        if let path = record.imagePath {
            resolved.imagePath = resolveStoredPath(path, under: AppPaths.imagesDirectory)
        }
        return resolved
    }

    private func resolveSQLiteQRCodePaths(_ record: QRCodeRecord) -> QRCodeRecord {
        var resolved = record
        resolved.imagePath = resolveStoredPath(record.imagePath, under: AppPaths.qrCodesDirectory)
        return resolved
    }

    private func normalizedQRCodeForSQLite(_ record: QRCodeRecord) -> QRCodeRecord {
        var normalized = record
        normalized.imagePath = normalizeManagedPath(record.imagePath, under: AppPaths.qrCodesDirectory)
        return normalized
    }

    private func normalizedSettingsForSQLite(_ settings: AppSettings) -> AppSettings {
        var normalized = settings
        if let path = settings.collageStyle.backgroundImagePath {
            normalized.collageStyle.backgroundImagePath = normalizeManagedPath(
                path,
                under: AppPaths.imagesDirectory
            )
        }
        return normalized
    }

    private func resolveSQLiteSettings(_ settings: AppSettings) -> AppSettings {
        var resolved = settings
        if let path = settings.collageStyle.backgroundImagePath {
            resolved.collageStyle.backgroundImagePath = resolveStoredPath(
                path,
                under: AppPaths.imagesDirectory
            )
        }
        return resolved
    }

    // MARK: - Dispatch Helpers

    private func withReadStoreSync<T>(_ work: (SQLiteDatabaseStore) throws -> T) throws -> T {
        guard let readPool = currentReadPool() else {
            throw SQLiteDatabaseError.openFailed(L("持久化尚未初始化", "Persistence is not initialized"))
        }
        return try readPool.withReader(work)
    }

    private func withReadStoreAsync<T: Sendable>(
        _ work: @escaping @Sendable (SQLiteDatabaseStore) throws -> T
    ) async throws -> T {
        guard let readPool = currentReadPool() else {
            throw SQLiteDatabaseError.openFailed(L("持久化尚未初始化", "Persistence is not initialized"))
        }
        return try await withCheckedThrowingContinuation { continuation in
            readQueue.async {
                do {
                    continuation.resume(returning: try readPool.withReader(work))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func onWriteQueue<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            writeQueue.async {
                do { continuation.resume(returning: try work()) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }
}

private final class SQLiteReadPool: @unchecked Sendable {
    private let sqliteURL: URL
    private let imageDirectory: URL
    private let qrCodeDirectory: URL
    private let semaphore = DispatchSemaphore(value: 3)
    private let lock = NSLock()
    private var idleStores: [SQLiteDatabaseStore] = []
    private var isClosed = false

    init(sqliteURL: URL, imageDirectory: URL, qrCodeDirectory: URL) {
        self.sqliteURL = sqliteURL
        self.imageDirectory = imageDirectory
        self.qrCodeDirectory = qrCodeDirectory
    }

    func withReader<T>(_ work: (SQLiteDatabaseStore) throws -> T) throws -> T {
        semaphore.wait()
        defer { semaphore.signal() }

        let store: SQLiteDatabaseStore
        lock.lock()
        if isClosed {
            lock.unlock()
            throw SQLiteDatabaseError.openFailed(L("持久化连接已关闭", "Persistence connection is closed"))
        }
        if let reused = idleStores.popLast() {
            store = reused
            lock.unlock()
        } else {
            lock.unlock()
            let opened = SQLiteDatabaseStore(
                databaseURL: sqliteURL,
                imageDirectory: imageDirectory,
                qrCodeDirectory: qrCodeDirectory
            )
            try opened.openReadOnly()
            store = opened
        }

        var succeeded = false
        defer {
            lock.lock()
            let shouldClose = isClosed || !succeeded
            if !shouldClose {
                idleStores.append(store)
            }
            lock.unlock()
            if shouldClose {
                store.close()
            }
        }
        let result = try work(store)
        succeeded = true
        return result
    }

    func closeAll() {
        lock.lock()
        isClosed = true
        let storesToClose = idleStores
        idleStores.removeAll()
        lock.unlock()
        for store in storesToClose {
            store.close()
        }
    }
}

private final class PersistenceCancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func cancel() {
        lock.lock()
        value = true
        lock.unlock()
    }
}
