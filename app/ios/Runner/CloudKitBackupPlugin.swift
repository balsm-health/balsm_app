import CloudKit
import Flutter
import Foundation

/// Answers packages/core/lib/src/backup/store/cloudkit_backup_store.dart.
/// Stores already-encrypted backup objects in the user's private CloudKit
/// database: record type `BackupObject`, recordName = path, `asset` holds the
/// bytes and `path` is the queryable copy of the name. Bytes and paths are
/// never logged.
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
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "put":
      guard let path = args?["path"] as? String, let bytes = args?["bytes"] as? FlutterStandardTypedData else {
        return result(Self.badArguments)
      }
      put(path: path, data: bytes.data, result: result)
    case "get":
      guard let path = args?["path"] as? String else { return result(Self.badArguments) }
      get(path: path, result: result)
    case "list":
      guard let prefix = args?["prefix"] as? String else { return result(Self.badArguments) }
      queryNames(prefix: prefix) { outcome in
        Self.reply(result, outcome.map { $0 as Any? })
      }
    case "delete":
      guard let path = args?["path"] as? String else { return result(Self.badArguments) }
      delete(ids: [CKRecord.ID(recordName: path)], result: result)
    case "deletePrefix":
      guard let prefix = args?["prefix"] as? String else { return result(Self.badArguments) }
      queryNames(prefix: prefix) { outcome in
        switch outcome {
        case .failure(let error): Self.reply(result, .failure(error))
        case .success(let names): self.delete(ids: names.map { CKRecord.ID(recordName: $0) }, result: result)
        }
      }
    case "accountStatus":
      accountStatus(result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Operations

  private func put(path: String, data: Data, result: @escaping FlutterResult) {
    let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    do {
      try data.write(to: tempUrl, options: .atomic)
    } catch {
      return result(FlutterError(code: "cloudkit", message: "Could not stage the upload", details: nil))
    }
    let cleanup = { try? FileManager.default.removeItem(at: tempUrl) }

    let recordId = CKRecord.ID(recordName: path)
    database.fetch(withRecordID: recordId) { [database] fetched, fetchError in
      if let fetchError, !Self.isUnknownItem(fetchError) {
        cleanup()
        return Self.reply(result, .failure(fetchError))
      }
      let record = fetched ?? CKRecord(recordType: Self.recordType, recordID: recordId)
      record["path"] = path as CKRecordValue
      record["asset"] = CKAsset(fileURL: tempUrl)

      let operation = CKModifyRecordsOperation(recordsToSave: [record], recordIDsToDelete: nil)
      operation.savePolicy = .allKeys
      operation.qualityOfService = .userInitiated
      // A quota failure is reported per record, not for the whole operation.
      var saveError: Error?
      operation.perRecordSaveBlock = { _, outcome in
        if case .failure(let error) = outcome { saveError = error }
      }
      operation.modifyRecordsResultBlock = { outcome in
        cleanup()
        if let saveError { return Self.reply(result, .failure(saveError)) }
        Self.reply(result, outcome.map { _ -> Any? in nil })
      }
      database.add(operation)
    }
  }

  private func get(path: String, result: @escaping FlutterResult) {
    database.fetch(withRecordID: CKRecord.ID(recordName: path)) { record, error in
      if let error {
        if Self.isUnknownItem(error) { return Self.replyOnMain(result, nil) }
        return Self.reply(result, .failure(error))
      }
      // The record exists, so an unreadable asset is an error, not "missing".
      guard let url = (record?["asset"] as? CKAsset)?.fileURL, let data = try? Data(contentsOf: url) else {
        return DispatchQueue.main.async {
          result(FlutterError(code: "cloudkit", message: "The stored asset could not be read", details: nil))
        }
      }
      Self.replyOnMain(result, FlutterStandardTypedData(bytes: data))
    }
  }

  private func delete(ids: [CKRecord.ID], result: @escaping FlutterResult) {
    guard !ids.isEmpty else { return Self.replyOnMain(result, nil) }
    // CloudKit caps one modify operation at 400 items.
    let batches = stride(from: 0, to: ids.count, by: 200).map { Array(ids[$0..<min($0 + 200, ids.count)]) }
    deleteBatches(batches[...], result: result)
  }

  private func deleteBatches(_ batches: ArraySlice<[CKRecord.ID]>, result: @escaping FlutterResult) {
    guard let batch = batches.first else { return Self.replyOnMain(result, nil) }
    let operation = CKModifyRecordsOperation(recordsToSave: nil, recordIDsToDelete: batch)
    operation.qualityOfService = .userInitiated
    // A missing record is fine; any other per-record failure must surface.
    var deleteError: Error?
    operation.perRecordDeleteBlock = { _, outcome in
      if case .failure(let error) = outcome, !Self.isUnknownItem(error), deleteError == nil { deleteError = error }
    }
    operation.modifyRecordsResultBlock = { [self] outcome in
      if let deleteError { return Self.reply(result, .failure(deleteError)) }
      switch outcome {
      case .failure(let error): Self.reply(result, .failure(error))
      case .success: deleteBatches(batches.dropFirst(), result: result)
      }
    }
    database.add(operation)
  }

  /// Every record name whose `path` begins with [prefix], across all pages.
  private func queryNames(prefix: String, completion: @escaping (Result<[String], Error>) -> Void) {
    // CloudKit refuses a BEGINSWITH value longer than 30 characters ("Limit
    // Exceeded"), and backup prefixes are longer. Query the first 30 and keep
    // the names that carry the whole prefix: a record's name is its path.
    let head = String(prefix.prefix(Self.maxBeginsWith))
    let query = CKQuery(recordType: Self.recordType, predicate: NSPredicate(format: "path BEGINSWITH %@", head))
    // A container that has never held a backup has no `BackupObject` record
    // type yet, and CloudKit answers a query for it with `unknownItem`. That
    // means "no backups", not "iCloud unreachable".
    collect(operation: CKQueryOperation(query: query), names: []) { outcome in
      switch outcome {
      case .success(let names): completion(.success(names.filter { $0.hasPrefix(prefix) }))
      case .failure(let error) where Self.isUnknownItem(error): completion(.success([]))
      case .failure: completion(outcome)
      }
    }
  }

  private func collect(
    operation: CKQueryOperation, names: [String], completion: @escaping (Result<[String], Error>) -> Void
  ) {
    var names = names
    operation.desiredKeys = []
    operation.qualityOfService = .userInitiated
    operation.recordMatchedBlock = { id, outcome in
      if case .success = outcome { names.append(id.recordName) }
    }
    operation.queryResultBlock = { [self] outcome in
      switch outcome {
      case .failure(let error): completion(.failure(error))
      case .success(let cursor):
        guard let cursor else { return completion(.success(names)) }
        collect(operation: CKQueryOperation(cursor: cursor), names: names, completion: completion)
      }
    }
    database.add(operation)
  }

  private func accountStatus(result: @escaping FlutterResult) {
    container.accountStatus { status, error in
      if let error { return Self.reply(result, .failure(error)) }
      let name: String
      switch status {
      case .available: name = "available"
      case .noAccount: name = "noAccount"
      case .restricted: name = "restricted"
      default: name = "temporarilyUnavailable"
      }
      Self.replyOnMain(result, name)
    }
  }

  // MARK: Replies

  /// CloudKit's limit on a BEGINSWITH query value.
  private static let maxBeginsWith = 30

  private static let badArguments = FlutterError(code: "cloudkit", message: "Invalid arguments", details: nil)

  private static func isUnknownItem(_ error: Error) -> Bool {
    (error as? CKError)?.code == .unknownItem
  }

  private static func reply(_ result: @escaping FlutterResult, _ outcome: Result<Any?, Error>) {
    switch outcome {
    case .success(let value): replyOnMain(result, value)
    case .failure(let error): DispatchQueue.main.async { result(flutterError(for: error)) }
    }
  }

  private static func replyOnMain(_ result: @escaping FlutterResult, _ value: Any?) {
    DispatchQueue.main.async { result(value) }
  }

  /// Never includes record contents: only the CloudKit error's description.
  private static func flutterError(for error: Error) -> FlutterError {
    switch (error as? CKError)?.code {
    case .quotaExceeded:
      return FlutterError(code: "quota", message: nil, details: nil)
    case .notAuthenticated, .accountTemporarilyUnavailable:
      return FlutterError(code: "noAccount", message: error.localizedDescription, details: nil)
    case .networkUnavailable, .networkFailure:
      return FlutterError(code: "network", message: error.localizedDescription, details: nil)
    default:
      return FlutterError(code: "cloudkit", message: error.localizedDescription, details: nil)
    }
  }
}
