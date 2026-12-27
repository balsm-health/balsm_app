import CloudKit
import Flutter
import Foundation

/// Answers packages/core/lib/src/own_sync/store/cloudkit_sync_store.dart.
/// Stores already-encrypted sync objects in the user's private CloudKit
/// database: record type `SyncObject` in the zone `BalsmSync`, apart from the
/// backup. `tag` is a keyed hash; the bytes are in `data`, or in `asset` when
/// they are large. A second zone holds one record with a random value, saved
/// to learn the time in iCloud. Nothing is decided here: every error goes to
/// Dart by its kind, and no name, tag or byte is ever logged.
final class CloudKitSyncPlugin {
  private static let recordType = "SyncObject"
  private static let containerId = "iCloud.app.balsm.health"
  private static let objects = CKRecordZone.ID(zoneName: "BalsmSync", ownerName: CKCurrentUserDefaultName)
  private static let clock = CKRecordZone.ID(zoneName: "BalsmSyncClock", ownerName: CKCurrentUserDefaultName)

  private let container = CKContainer(identifier: CloudKitSyncPlugin.containerId)
  private var database: CKDatabase { container.privateCloudDatabase }

  /// Counts the changes of the iCloud account. Dart is given the number with
  /// the account's id and sends it back with every call. Main thread only.
  private var session = 0
  private var observer: NSObjectProtocol?

  static func register(messenger: FlutterBinaryMessenger) {
    let plugin = CloudKitSyncPlugin()
    plugin.observer = NotificationCenter.default.addObserver(
      forName: .CKAccountChanged, object: nil, queue: .main
    ) { [weak plugin] _ in plugin?.session += 1 }
    let channel = FlutterMethodChannel(name: "balsm/cloudkit_sync", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in plugin.handle(call, result: result) }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "account" { return account(result: result) }
    guard let args = call.arguments as? [String: Any], let started = args["session"] as? Int else {
      return result(Self.badArguments)
    }
    guard started == session else { return result(Self.accountChanged) }
    // An answer that comes after the account changed is not one of this account.
    let reply: Reply = { [weak self] outcome in
      DispatchQueue.main.async {
        guard self?.session == started else { return result(Self.accountChanged) }
        switch outcome {
        case .success(let value): result(value)
        case .failure(let error): result(Self.flutterError(for: error))
        }
      }
    }
    let name = args["name"] as? String
    switch call.method {
    case "createZone":
      createZone((args["isClock"] as? Bool ?? false) ? Self.clock : Self.objects, reply: reply)
    case "changes":
      changes(since: (args["cursor"] as? FlutterStandardTypedData)?.data, reply: reply)
    case "get":
      guard let name else { return result(Self.badArguments) }
      get(name: name, reply: reply)
    case "put":
      guard let name, let tag = args["tag"] as? String, let bytes = args["bytes"] as? FlutterStandardTypedData else {
        return result(Self.badArguments)
      }
      put(
        name: name, tag: tag, data: bytes.data, asAsset: args["asAsset"] as? Bool ?? false,
        removing: args["removing"] as? [String] ?? [], reply: reply)
    case "delete":
      guard let names = args["names"] as? [String] else { return result(Self.badArguments) }
      delete(names: names, reply: reply)
    case "time":
      time(reply: reply)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private typealias Reply = (Result<Any?, Error>) -> Void

  // MARK: Operations

  /// The account's id in this container: it says nothing else about it.
  private func account(result: @escaping FlutterResult) {
    let started = session
    container.fetchUserRecordID { [weak self] id, error in
      DispatchQueue.main.async {
        guard self?.session == started else { return result(Self.accountChanged) }
        guard let id else { return result(Self.flutterError(for: error ?? CKError(.internalError))) }
        result(["id": id.recordName, "session": started])
      }
    }
  }

  private func createZone(_ id: CKRecordZone.ID, reply: @escaping Reply) {
    let operation = CKModifyRecordZonesOperation(recordZonesToSave: [CKRecordZone(zoneID: id)], recordZoneIDsToDelete: nil)
    operation.qualityOfService = .userInitiated
    operation.modifyRecordZonesResultBlock = { outcome in reply(outcome.map { _ -> Any? in nil }) }
    database.add(operation)
  }

  /// Everything that changed in the zone since a token, all pages. One record
  /// that cannot be read fails it all: the new token would skip it for good.
  private func changes(since cursor: Data?, reply: @escaping Reply) {
    var token: CKServerChangeToken?
    if let cursor {
      token = try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: cursor)
      guard token != nil else { return reply(.failure(CKError(.changeTokenExpired))) }
    }
    let configuration = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
    configuration.previousServerChangeToken = token
    configuration.desiredKeys = ["tag"]
    let operation = CKFetchRecordZoneChangesOperation(
      recordZoneIDs: [Self.objects], configurationsByRecordZoneID: [Self.objects: configuration])
    operation.fetchAllChanges = true
    operation.qualityOfService = .userInitiated
    var present: [String: [String: Any]] = [:]
    var removed = Set<String>()
    var next: CKServerChangeToken?
    var failure: Error?
    operation.recordWasChangedBlock = { id, outcome in
      switch outcome {
      case .failure(let error): failure = failure ?? error
      case .success(let record):
        removed.remove(id.recordName)
        present[id.recordName] = [
          "name": id.recordName, "tag": record["tag"] as? String ?? "", "at": Self.milliseconds(record.creationDate),
        ]
      }
    }
    operation.recordWithIDWasDeletedBlock = { id, _ in
      present[id.recordName] = nil
      removed.insert(id.recordName)
    }
    operation.recordZoneFetchResultBlock = { _, outcome in
      switch outcome {
      case .failure(let error): failure = failure ?? error
      case .success(let zone): next = zone.serverChangeToken
      }
    }
    operation.fetchRecordZoneChangesResultBlock = { outcome in
      if let failure { return reply(.failure(failure)) }
      if case .failure(let error) = outcome { return reply(.failure(error)) }
      guard let next, let data = try? NSKeyedArchiver.archivedData(withRootObject: next, requiringSecureCoding: true)
      else { return reply(.failure(CKError(.internalError))) }
      reply(
        .success([
          "present": Array(present.values), "removed": Array(removed), "cursor": FlutterStandardTypedData(bytes: data),
        ]))
    }
    database.add(operation)
  }

  /// Nil: the record is there, but its bytes cannot be read now. One that is
  /// not there is the error `missing`.
  private func get(name: String, reply: @escaping Reply) {
    database.fetch(withRecordID: CKRecord.ID(recordName: name, zoneID: Self.objects)) { record, error in
      guard let record else { return reply(.failure(error ?? CKError(.internalError))) }
      let stored = record["data"] as? Data
      let file = (record["asset"] as? CKAsset)?.fileURL
      let data = stored ?? file.flatMap { try? Data(contentsOf: $0) }
      reply(.success(data.map { FlutterStandardTypedData(bytes: $0) } as Any?))
    }
  }

  /// Saves a new record and removes others, all or nothing. A name that is
  /// taken is the error `exists`: a record is never written over.
  private func put(
    name: String, tag: String, data: Data, asAsset: Bool, removing: [String], reply: @escaping Reply
  ) {
    let record = CKRecord(recordType: Self.recordType, recordID: CKRecord.ID(recordName: name, zoneID: Self.objects))
    record["tag"] = tag
    var staged: URL?
    if asAsset {
      let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      do {
        try data.write(to: url, options: .atomic)
      } catch {
        return reply(.failure(error))
      }
      record["asset"] = CKAsset(fileURL: url)
      staged = url
    } else {
      record["data"] = data
    }
    save(record, removing: removing, policy: .ifServerRecordUnchanged) { outcome in
      if let staged { try? FileManager.default.removeItem(at: staged) }
      reply(outcome.map { Self.milliseconds($0.creationDate) as Any? })
    }
  }

  private func save(
    _ record: CKRecord, removing: [String], policy: CKModifyRecordsOperation.RecordSavePolicy,
    completion: @escaping (Result<CKRecord, Error>) -> Void
  ) {
    let operation = CKModifyRecordsOperation(
      recordsToSave: [record],
      recordIDsToDelete: removing.map { CKRecord.ID(recordName: $0, zoneID: Self.objects) })
    operation.savePolicy = policy
    operation.isAtomic = true
    operation.qualityOfService = .userInitiated
    var saved: CKRecord?
    operation.perRecordSaveBlock = { _, outcome in saved = try? outcome.get() }
    operation.modifyRecordsResultBlock = { outcome in
      if case .failure(let error) = outcome { return completion(.failure(error)) }
      guard let saved else { return completion(.failure(CKError(.internalError))) }
      completion(.success(saved))
    }
    database.add(operation)
  }

  private func delete(names: [String], reply: @escaping Reply) {
    let operation = CKModifyRecordsOperation(
      recordsToSave: nil, recordIDsToDelete: names.map { CKRecord.ID(recordName: $0, zoneID: Self.objects) })
    operation.isAtomic = false
    operation.qualityOfService = .userInitiated
    // A record that is gone already is fine; any other failure must surface.
    var failure: Error?
    operation.perRecordDeleteBlock = { _, outcome in
      if case .failure(let error) = outcome, (error as? CKError)?.code != .unknownItem { failure = failure ?? error }
    }
    operation.modifyRecordsResultBlock = { outcome in
      if let failure { return reply(.failure(failure)) }
      if case .failure(let error) = outcome, Self.cause(of: error)?.code != .unknownItem {
        return reply(.failure(error))
      }
      reply(.success(nil))
    }
    database.add(operation)
  }

  /// The time iCloud gives a record that is saved now.
  private func time(reply: @escaping Reply) {
    let record = CKRecord(
      recordType: Self.recordType, recordID: CKRecord.ID(recordName: "clock", zoneID: Self.clock))
    // Something new, or iCloud may see nothing to store.
    record["tag"] = UUID().uuidString
    save(record, removing: [], policy: .allKeys) { outcome in
      reply(outcome.map { Self.milliseconds($0.modificationDate) as Any? })
    }
  }

  // MARK: Replies

  private static let badArguments = FlutterError(code: "cloudkit", message: nil, details: nil)
  private static let accountChanged = FlutterError(code: "accountChanged", message: nil, details: nil)

  /// 0 when iCloud gave no time, which Dart refuses.
  private static func milliseconds(_ date: Date?) -> Int {
    Int(((date?.timeIntervalSince1970 ?? 0) * 1000).rounded())
  }

  /// What went wrong, out of an error that stands for several.
  private static func cause(of error: Error) -> CKError? {
    guard let error = error as? CKError else { return nil }
    guard error.code == .partialFailure, let all = error.partialErrorsByItemID?.values else { return error }
    let causes = all.compactMap { $0 as? CKError }
    return causes.first { $0.code != .batchRequestFailed } ?? causes.first ?? error
  }

  /// Only the kind of error, and how long to wait: no text of CloudKit's.
  private static func flutterError(for error: Error) -> FlutterError {
    let cause = Self.cause(of: error)
    let code: String
    var details: Any?
    switch cause?.code {
    case .quotaExceeded: code = "quota"
    case .notAuthenticated, .accountTemporarilyUnavailable, .managedAccountRestricted: code = "noAccount"
    case .networkUnavailable, .networkFailure: code = "network"
    case .requestRateLimited, .serviceUnavailable, .zoneBusy, .serverResponseLost:
      code = "busy"
      details = cause?.retryAfterSeconds
    case .limitExceeded: code = "limit"
    case .changeTokenExpired: code = "cursorExpired"
    case .zoneNotFound: code = "zoneMissing"
    case .userDeletedZone: code = "zoneDeleted"
    case .unknownItem: code = "missing"
    case .serverRecordChanged:
      code = "exists"
      details = milliseconds(cause?.serverRecord?.creationDate)
    default: code = "cloudkit"
    }
    return FlutterError(code: code, message: nil, details: details)
  }
}
