import CloudKit
import Flutter
import Foundation

/// Answers packages/core/lib/src/backup/store/cloudkit_backup_store.dart.
/// Stores already-encrypted backup objects in the user's private CloudKit
/// database: record type `BackupObject`, recordName = path, `asset` holds the
/// bytes and `path` is the queryable copy of the name. Bytes and paths are
/// never logged. Every call has limits, given by Dart (`CloudKitWait`): one
/// iCloud does not answer ends as `silent`, never as "not there".
final class CloudKitBackupPlugin {
  private static let recordType = "BackupObject"
  private static let containerId = "iCloud.app.balsm.health"

  private let container = CKContainer(identifier: CloudKitBackupPlugin.containerId)
  private var database: CKDatabase { container.privateCloudDatabase }

  static func register(messenger: FlutterBinaryMessenger) {
    let plugin = CloudKitBackupPlugin()
    let channel = FlutterMethodChannel(name: "balsm/cloudkit", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in plugin.handle(call, result: result) }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any], let quiet = args["quiet"] as? Int,
      let atMost = args["atMost"] as? Int
    else { return result(Self.badArguments) }
    let path = args["path"] as? String
    let prefix = args["prefix"] as? String
    func newWait() -> CloudKitWait {
      CloudKitWait(quiet: TimeInterval(quiet), atMost: TimeInterval(atMost)) { outcome in
        switch outcome {
        case .success(let value): result(value)
        case .failure(let error): result(Self.flutterError(for: error))
        }
      }
    }
    switch call.method {
    case "put":
      guard let path, let bytes = args["bytes"] as? FlutterStandardTypedData else { return result(Self.badArguments) }
      put(path: path, data: bytes.data, wait: newWait())
    case "get":
      guard let path else { return result(Self.badArguments) }
      get(path: path, wait: newWait())
    case "list":
      guard let prefix else { return result(Self.badArguments) }
      let wait = newWait()
      queryNames(prefix: prefix, wait: wait) { outcome in wait.end(outcome.map { $0 as Any? }) }
    case "delete":
      guard let path else { return result(Self.badArguments) }
      delete(ids: [CKRecord.ID(recordName: path)], wait: newWait())
    case "deletePrefix":
      guard let prefix else { return result(Self.badArguments) }
      let wait = newWait()
      queryNames(prefix: prefix, wait: wait) { outcome in
        switch outcome {
        case .failure(let error): wait.end(.failure(error))
        case .success(let names): self.delete(ids: names.map { CKRecord.ID(recordName: $0) }, wait: wait)
        }
      }
    case "accountStatus":
      accountStatus(wait: newWait())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Operations

  private func put(path: String, data: Data, wait: CloudKitWait) {
    let recordId = CKRecord.ID(recordName: path)
    fetch(recordId, desiredKeys: [], wait: wait) { [self] outcome in
      let record: CKRecord
      switch outcome {
      case .success(let found): record = found
      case .failure(let error) where Self.isUnknownItem(error):
        record = CKRecord(recordType: Self.recordType, recordID: recordId)
      case .failure(let error): return wait.end(.failure(error))
      }
      let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      do {
        try data.write(to: tempUrl, options: .atomic)
      } catch {
        return wait.end(.failure(error))
      }
      record["path"] = path as CKRecordValue
      record["asset"] = CKAsset(fileURL: tempUrl)

      let operation = CKModifyRecordsOperation(recordsToSave: [record], recordIDsToDelete: nil)
      operation.savePolicy = .allKeys
      operation.perRecordProgressBlock = { _, _ in wait.isAlive() }
      // A quota failure is reported per record, not for the whole operation.
      var saveError: Error?
      operation.perRecordSaveBlock = { _, outcome in
        if case .failure(let error) = outcome { saveError = error }
      }
      operation.modifyRecordsResultBlock = { outcome in
        try? FileManager.default.removeItem(at: tempUrl)
        if let saveError { return wait.end(.failure(saveError)) }
        wait.end(outcome.map { _ -> Any? in nil })
      }
      wait.runNext(operation, in: database) { try? FileManager.default.removeItem(at: tempUrl) }
    }
  }

  private func get(path: String, wait: CloudKitWait) {
    fetch(CKRecord.ID(recordName: path), desiredKeys: nil, wait: wait) { outcome in
      switch outcome {
      case .failure(let error) where Self.isUnknownItem(error): wait.end(.success(nil))
      case .failure(let error): wait.end(.failure(error))
      case .success(let record):
        // The record exists, so an unreadable asset is an error, not "missing".
        guard let url = (record["asset"] as? CKAsset)?.fileURL, let data = try? Data(contentsOf: url) else {
          return wait.end(.failure(CKError(.assetFileNotFound)))
        }
        wait.end(.success(FlutterStandardTypedData(bytes: data)))
      }
    }
  }

  /// One record; [desiredKeys] nil brings its file too.
  private func fetch(
    _ id: CKRecord.ID, desiredKeys: [CKRecord.FieldKey]?, wait: CloudKitWait,
    completion: @escaping (Result<CKRecord, Error>) -> Void
  ) {
    let operation = CKFetchRecordsOperation(recordIDs: [id])
    operation.desiredKeys = desiredKeys
    var found: Result<CKRecord, Error>?
    operation.perRecordProgressBlock = { _, _ in wait.isAlive() }
    operation.perRecordResultBlock = { _, outcome in found = outcome }
    operation.fetchRecordsResultBlock = { outcome in
      if let found { return completion(found) }
      switch outcome {
      case .failure(let error): completion(.failure(error))
      case .success: completion(.failure(CKError(.internalError)))
      }
    }
    wait.runNext(operation, in: database)
  }

  private func delete(ids: [CKRecord.ID], wait: CloudKitWait) {
    // CloudKit caps one modify operation at 400 items.
    let batches = stride(from: 0, to: ids.count, by: 200).map { Array(ids[$0..<min($0 + 200, ids.count)]) }
    deleteBatches(batches[...], wait: wait)
  }

  private func deleteBatches(_ batches: ArraySlice<[CKRecord.ID]>, wait: CloudKitWait) {
    guard let batch = batches.first else { return wait.end(.success(nil)) }
    let operation = CKModifyRecordsOperation(recordsToSave: nil, recordIDsToDelete: batch)
    // A missing record is fine; any other per-record failure must surface.
    var deleteError: Error?
    operation.perRecordDeleteBlock = { _, outcome in
      wait.isAlive()
      if case .failure(let error) = outcome, !Self.isUnknownItem(error), deleteError == nil { deleteError = error }
    }
    operation.modifyRecordsResultBlock = { [self] outcome in
      if let deleteError { return wait.end(.failure(deleteError)) }
      switch outcome {
      case .failure(let error): wait.end(.failure(error))
      case .success: deleteBatches(batches.dropFirst(), wait: wait)
      }
    }
    wait.runNext(operation, in: database)
  }

  /// Every record name whose `path` begins with [prefix], across all pages.
  private func queryNames(
    prefix: String, wait: CloudKitWait, completion: @escaping (Result<[String], Error>) -> Void
  ) {
    // CloudKit refuses a BEGINSWITH value longer than 30 characters ("Limit
    // Exceeded"), and backup prefixes are longer. Query the first 30 and keep
    // the names that carry the whole prefix: a record's name is its path.
    let head = String(prefix.prefix(Self.maxBeginsWith))
    let query = CKQuery(recordType: Self.recordType, predicate: NSPredicate(format: "path BEGINSWITH %@", head))
    // A container that has never held a backup has no `BackupObject` record
    // type yet, and CloudKit answers a query for it with `unknownItem`. That
    // means "no backups", not "iCloud unreachable".
    collect(operation: CKQueryOperation(query: query), names: [], wait: wait) { outcome in
      switch outcome {
      case .success(let names): completion(.success(names.filter { $0.hasPrefix(prefix) }))
      case .failure(let error) where Self.isUnknownItem(error): completion(.success([]))
      case .failure: completion(outcome)
      }
    }
  }

  private func collect(
    operation: CKQueryOperation, names: [String], wait: CloudKitWait,
    completion: @escaping (Result<[String], Error>) -> Void
  ) {
    var names = names
    operation.desiredKeys = []
    // Listed, it is there: only its name is wanted, readable or not.
    operation.recordMatchedBlock = { id, _ in
      wait.isAlive()
      names.append(id.recordName)
    }
    operation.queryResultBlock = { [self] outcome in
      switch outcome {
      case .failure(let error): completion(.failure(error))
      case .success(let cursor):
        guard let cursor else { return completion(.success(names)) }
        collect(operation: CKQueryOperation(cursor: cursor), names: names, wait: wait, completion: completion)
      }
    }
    wait.runNext(operation, in: database)
  }

  /// Cannot be cancelled; an answer after the limit is dropped.
  private func accountStatus(wait: CloudKitWait) {
    container.accountStatus { status, error in
      if let error { return wait.end(.failure(error)) }
      let name: String
      switch status {
      case .available: name = "available"
      case .noAccount: name = "noAccount"
      case .restricted: name = "restricted"
      default: name = "temporarilyUnavailable"
      }
      wait.end(.success(name))
    }
  }

  // MARK: Replies

  /// CloudKit's limit on a BEGINSWITH query value.
  private static let maxBeginsWith = 30

  private static let badArguments = FlutterError(code: "cloudkit", message: "Invalid arguments", details: nil)

  private static func isUnknownItem(_ error: Error) -> Bool {
    (error as? CKError)?.code == .unknownItem
  }

  /// Never includes record contents: only the CloudKit error's description.
  private static func flutterError(for error: Error) -> FlutterError {
    if error is CloudKitWait.Silent { return FlutterError(code: "silent", message: nil, details: nil) }
    switch (error as? CKError)?.code {
    case .quotaExceeded:
      return FlutterError(code: "quota", message: nil, details: nil)
    // iOS wants the password of the Apple Account again.
    case .accountTemporarilyUnavailable:
      return FlutterError(code: "silent", message: nil, details: nil)
    case .notAuthenticated:
      return FlutterError(code: "noAccount", message: error.localizedDescription, details: nil)
    case .networkUnavailable, .networkFailure:
      return FlutterError(code: "network", message: error.localizedDescription, details: nil)
    // Too many requests at once, or iCloud is busy: with the seconds to wait.
    case .requestRateLimited, .serviceUnavailable, .zoneBusy:
      return FlutterError(code: "busy", message: nil, details: (error as? CKError)?.retryAfterSeconds)
    default:
      return FlutterError(code: "cloudkit", message: error.localizedDescription, details: nil)
    }
  }
}
