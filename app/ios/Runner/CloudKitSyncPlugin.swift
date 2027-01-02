import CloudKit
import Flutter
import Foundation

/// Answers packages/core/lib/src/own_sync/store/cloudkit_sync_store.dart.
/// Stores already-encrypted sync objects in the user's private CloudKit
/// database: record type `SyncObject` in the zone `BalsmSync`, apart from the
/// backup. `tag` is a keyed hash; the bytes are in `data`, or in `asset` when
/// they are large. A second zone holds one record with a random value, saved
/// to learn the time in iCloud. Nothing is decided here: every error goes to
/// Dart by its kind, and no name, tag or byte is ever logged. Every call has
/// limits, given by Dart (`CloudKitWait`).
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
    guard let args = call.arguments as? [String: Any], let quiet = args["quiet"] as? Int,
      let atMost = args["atMost"] as? Int
    else { return result(Self.badArguments) }
    let started = args["session"] as? Int ?? session
    guard started == session else { return result(Self.accountChanged) }
    // An answer that comes after the account changed is not one of this account.
    let wait = CloudKitWait(quiet: TimeInterval(quiet), atMost: TimeInterval(atMost)) { [weak self] outcome in
      guard self?.session == started else { return result(Self.accountChanged) }
      switch outcome {
      case .success(let value): result(value)
      case .failure(let error): result(Self.flutterError(for: error))
      }
    }
    if call.method == "account" { return account(session: started, wait: wait) }
    guard args["session"] != nil else { return wait.end(.failure(CKError(.invalidArguments))) }
    let name = args["name"] as? String
    switch call.method {
    case "createZone":
      createZone((args["isClock"] as? Bool ?? false) ? Self.clock : Self.objects, wait: wait)
    case "changes":
      changes(since: (args["cursor"] as? FlutterStandardTypedData)?.data, wait: wait)
    case "get":
      guard let name else { return wait.end(.failure(CKError(.invalidArguments))) }
      get(name: name, wait: wait)
    case "has":
      guard let name else { return wait.end(.failure(CKError(.invalidArguments))) }
      has(name: name, wait: wait)
    case "getFile":
      guard let name, let path = args["path"] as? String else {
        return wait.end(.failure(CKError(.invalidArguments)))
      }
      getFile(name: name, into: URL(fileURLWithPath: path), wait: wait)
    case "put":
      guard let name, let tag = args["tag"] as? String else {
        return wait.end(.failure(CKError(.invalidArguments)))
      }
      let removing = args["removing"] as? [String] ?? []
      if let path = args["path"] as? String {
        return putFile(name: name, tag: tag, file: URL(fileURLWithPath: path), removing: removing, wait: wait)
      }
      guard let bytes = args["bytes"] as? FlutterStandardTypedData else {
        return wait.end(.failure(CKError(.invalidArguments)))
      }
      put(
        name: name, tag: tag, data: bytes.data, asAsset: args["asAsset"] as? Bool ?? false,
        removing: removing, wait: wait)
    case "delete":
      guard let names = args["names"] as? [String] else { return wait.end(.failure(CKError(.invalidArguments))) }
      delete(names: names, wait: wait)
    case "time":
      time(wait: wait)
    default:
      wait.end(.failure(CKError(.invalidArguments)))
    }
  }

  // MARK: Operations

  /// The account's id in this container: it says nothing else about it. The
  /// status is asked first: it can tell that iOS wants the password again,
  /// where asking for the id may never be answered. Neither call can be
  /// cancelled; an answer after the limit is dropped.
  private func account(session: Int, wait: CloudKitWait) {
    container.accountStatus { [container] status, _ in
      switch status {
      case .noAccount, .restricted: return wait.end(.failure(CKError(.notAuthenticated)))
      case .temporarilyUnavailable: return wait.end(.failure(CloudKitWait.Silent()))
      default: break
      }
      container.fetchUserRecordID { id, error in
        guard let id else { return wait.end(.failure(error ?? CKError(.internalError))) }
        wait.end(.success(["id": id.recordName, "session": session]))
      }
    }
  }

  private func createZone(_ id: CKRecordZone.ID, wait: CloudKitWait) {
    let operation = CKModifyRecordZonesOperation(recordZonesToSave: [CKRecordZone(zoneID: id)], recordZoneIDsToDelete: nil)
    // As for records: why a zone was refused is told only here.
    var failure: Error?
    operation.perRecordZoneSaveBlock = { _, outcome in
      if case .failure(let error) = outcome { failure = error }
    }
    operation.modifyRecordZonesResultBlock = { outcome in
      if let failure { return wait.end(.failure(failure)) }
      wait.end(outcome.map { _ -> Any? in nil })
    }
    wait.run(operation, in: database)
  }

  /// Everything that changed in the zone since a token, all pages. One record
  /// that cannot be read fails it all: the new token would skip it for good.
  private func changes(since cursor: Data?, wait: CloudKitWait) {
    var token: CKServerChangeToken?
    if let cursor {
      token = try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: cursor)
      guard token != nil else { return wait.end(.failure(CKError(.changeTokenExpired))) }
    }
    let configuration = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
    configuration.previousServerChangeToken = token
    configuration.desiredKeys = ["tag"]
    let operation = CKFetchRecordZoneChangesOperation(
      recordZoneIDs: [Self.objects], configurationsByRecordZoneID: [Self.objects: configuration])
    operation.fetchAllChanges = true
    var present: [String: [String: Any]] = [:]
    var removed = Set<String>()
    var next: CKServerChangeToken?
    var failure: Error?
    operation.recordWasChangedBlock = { id, outcome in
      wait.isAlive()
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
      wait.isAlive()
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
      if let failure { return wait.end(.failure(failure)) }
      if case .failure(let error) = outcome { return wait.end(.failure(error)) }
      guard let next, let data = try? NSKeyedArchiver.archivedData(withRootObject: next, requiringSecureCoding: true)
      else { return wait.end(.failure(CKError(.internalError))) }
      wait.end(
        .success([
          "present": Array(present.values), "removed": Array(removed), "cursor": FlutterStandardTypedData(bytes: data),
        ]))
    }
    wait.run(operation, in: database)
  }

  /// Nil: the record is there, but its bytes cannot be read now. One that is
  /// not there is the error `missing`.
  private func get(name: String, wait: CloudKitWait) {
    fetch(name: name, wait: wait) { record in
      let stored = record["data"] as? Data
      let file = (record["asset"] as? CKAsset)?.fileURL
      let data = stored ?? file.flatMap { try? Data(contentsOf: $0) }
      wait.end(.success(data.map { FlutterStandardTypedData(bytes: $0) } as Any?))
    }
  }

  /// Whether the record is there; its bytes stay in iCloud.
  private func has(name: String, wait: CloudKitWait) {
    fetch(name: name, keys: ["tag"], wait: wait) { _ in wait.end(.success(true)) }
  }

  /// Puts the record's bytes at `target`, in place of what is there. False:
  /// the record is there, but its bytes cannot be had now.
  private func getFile(name: String, into target: URL, wait: CloudKitWait) {
    fetch(name: name, wait: wait) { record in
      do {
        if let stored = record["data"] as? Data {
          try stored.write(to: target, options: .atomic)
        } else if let source = (record["asset"] as? CKAsset)?.fileURL {
          // iCloud's own copy is only lent, and gone after this.
          try? FileManager.default.removeItem(at: target)
          try FileManager.default.copyItem(at: source, to: target)
        } else {
          return wait.end(.success(false))
        }
        wait.end(.success(true))
      } catch {
        wait.end(.failure(error))
      }
    }
  }

  private func fetch(
    name: String, keys: [String]? = nil, wait: CloudKitWait, completion: @escaping (CKRecord) -> Void
  ) {
    let operation = CKFetchRecordsOperation(recordIDs: [CKRecord.ID(recordName: name, zoneID: Self.objects)])
    operation.desiredKeys = keys
    var found: Result<CKRecord, Error>?
    operation.perRecordProgressBlock = { _, _ in wait.isAlive() }
    operation.perRecordResultBlock = { _, outcome in found = outcome }
    operation.fetchRecordsResultBlock = { outcome in
      switch (found, outcome) {
      case (.success(let record)?, _): completion(record)
      case (.failure(let error)?, _), (nil, .failure(let error)): wait.end(.failure(error))
      case (nil, .success): wait.end(.failure(CKError(.internalError)))
      }
    }
    wait.run(operation, in: database)
  }

  /// Saves a new record and removes others, all or nothing. A name that is
  /// taken is the error `exists`: a record is never written over.
  private func put(
    name: String, tag: String, data: Data, asAsset: Bool, removing: [String], wait: CloudKitWait
  ) {
    let record = CKRecord(recordType: Self.recordType, recordID: CKRecord.ID(recordName: name, zoneID: Self.objects))
    record["tag"] = tag
    var staged: URL?
    if asAsset {
      let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      do {
        try data.write(to: url, options: .atomic)
      } catch {
        return wait.end(.failure(error))
      }
      record["asset"] = CKAsset(fileURL: url)
      staged = url
    } else {
      record["data"] = data
    }
    save(record, removing: removing, policy: .ifServerRecordUnchanged, wait: wait) { outcome in
      if let staged { try? FileManager.default.removeItem(at: staged) }
      wait.end(outcome.map { Self.milliseconds($0.creationDate) as Any? })
    }
  }

  /// The same for a file that Dart keeps in place until this is answered.
  private func putFile(name: String, tag: String, file: URL, removing: [String], wait: CloudKitWait) {
    let record = CKRecord(recordType: Self.recordType, recordID: CKRecord.ID(recordName: name, zoneID: Self.objects))
    record["tag"] = tag
    record["asset"] = CKAsset(fileURL: file)
    save(record, removing: removing, policy: .ifServerRecordUnchanged, wait: wait) { outcome in
      wait.end(outcome.map { Self.milliseconds($0.creationDate) as Any? })
    }
  }

  private func save(
    _ record: CKRecord, removing: [String], policy: CKModifyRecordsOperation.RecordSavePolicy,
    wait: CloudKitWait, completion: @escaping (Result<CKRecord, Error>) -> Void
  ) {
    let operation = CKModifyRecordsOperation(
      recordsToSave: [record],
      recordIDsToDelete: removing.map { CKRecord.ID(recordName: $0, zoneID: Self.objects) })
    operation.savePolicy = policy
    operation.isAtomic = true
    operation.perRecordProgressBlock = { _, _ in wait.isAlive() }
    // iCloud tells why a record was refused only here: the operation as a whole
    // then still ends as a success.
    var saved: CKRecord?
    var failures: [Error] = []
    operation.perRecordSaveBlock = { _, outcome in
      switch outcome {
      case .success(let record): saved = record
      case .failure(let error): failures.append(error)
      }
    }
    operation.perRecordDeleteBlock = { _, outcome in
      if case .failure(let error) = outcome { failures.append(error) }
    }
    operation.modifyRecordsResultBlock = { outcome in
      // All or nothing: the others are only told that one was refused.
      if let failure = failures.first(where: { ($0 as? CKError)?.code != .batchRequestFailed }) ?? failures.first {
        return completion(.failure(failure))
      }
      if case .failure(let error) = outcome { return completion(.failure(error)) }
      guard let saved else { return completion(.failure(CKError(.internalError))) }
      completion(.success(saved))
    }
    wait.run(operation, in: database)
  }

  private func delete(names: [String], wait: CloudKitWait) {
    let operation = CKModifyRecordsOperation(
      recordsToSave: nil, recordIDsToDelete: names.map { CKRecord.ID(recordName: $0, zoneID: Self.objects) })
    operation.isAtomic = false
    // A record that is gone already is fine; any other failure must surface.
    var failure: Error?
    operation.perRecordDeleteBlock = { _, outcome in
      if case .failure(let error) = outcome, (error as? CKError)?.code != .unknownItem { failure = failure ?? error }
    }
    operation.modifyRecordsResultBlock = { outcome in
      if let failure { return wait.end(.failure(failure)) }
      if case .failure(let error) = outcome, Self.cause(of: error)?.code != .unknownItem {
        return wait.end(.failure(error))
      }
      wait.end(.success(nil))
    }
    wait.run(operation, in: database)
  }

  /// The time iCloud gives a record that is saved now.
  private func time(wait: CloudKitWait) {
    let record = CKRecord(
      recordType: Self.recordType, recordID: CKRecord.ID(recordName: "clock", zoneID: Self.clock))
    // Something new, or iCloud may see nothing to store.
    record["tag"] = UUID().uuidString
    save(record, removing: [], policy: .allKeys, wait: wait) { outcome in
      wait.end(outcome.map { Self.milliseconds($0.modificationDate) as Any? })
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
    if error is CloudKitWait.Silent { return FlutterError(code: "silent", message: nil, details: nil) }
    let cause = Self.cause(of: error)
    let code: String
    var details: Any?
    switch cause?.code {
    case .quotaExceeded: code = "quota"
    case .notAuthenticated, .managedAccountRestricted: code = "noAccount"
    // iOS wants the password of the Apple Account again.
    case .accountTemporarilyUnavailable: code = "silent"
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
