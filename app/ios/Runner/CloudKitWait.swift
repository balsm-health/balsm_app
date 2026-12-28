import CloudKit
import Foundation

/// The wait for one answer of iCloud. While iOS wants the password of the
/// Apple Account an operation is never answered, so the wait ends by itself:
/// after `quiet` seconds without a sign of life, or `atMost` in all. The
/// operation is cancelled then, and what still comes of it is dropped. A call
/// may take several operations, one after the other.
///
/// While iOS keeps the app asleep nothing can move: that time does not count.
final class CloudKitWait {
  struct Silent: Error {}

  /// Later than this, the app was not running in between.
  private static let oversleep: UInt64 = 5_000_000_000

  private let quiet: TimeInterval
  private let atMost: TimeInterval
  private let lock = NSLock()
  private var signOfLife = DispatchTime.now()

  // Main thread only.
  private var last: DispatchTime
  private var answer: ((Result<Any?, Error>) -> Void)?
  private var operation: CKDatabaseOperation?
  private var timer: DispatchWorkItem?

  /// `answer` is called once, on the main thread. Made there, too.
  init(quiet: TimeInterval, atMost: TimeInterval, answer: @escaping (Result<Any?, Error>) -> Void) {
    self.quiet = quiet
    self.atMost = atMost
    self.answer = answer
    last = .now() + atMost
    look()
  }

  /// Any thread, for a further operation of the same call. `tooLate` is called
  /// in its place when the wait is over.
  func runNext(_ operation: CKDatabaseOperation, in database: CKDatabase, tooLate: @escaping () -> Void = {}) {
    isAlive()
    DispatchQueue.main.async { [self] in
      guard answer != nil else { return tooLate() }
      run(operation, in: database)
    }
  }

  /// Main thread. The limits are iCloud's own ones as well: those end a slow
  /// connection, but not a wait for a password.
  func run(_ operation: CKDatabaseOperation, in database: CKDatabase) {
    let configuration = CKOperation.Configuration()
    configuration.qualityOfService = .userInitiated
    configuration.timeoutIntervalForRequest = quiet
    configuration.timeoutIntervalForResource = atMost
    operation.configuration = configuration
    self.operation = operation
    database.add(operation)
  }

  /// Something moved. Any thread.
  func isAlive() {
    lock.lock()
    signOfLife = .now()
    lock.unlock()
  }

  /// Any thread. Only the first counts.
  func end(_ outcome: Result<Any?, Error>) {
    DispatchQueue.main.async { [self] in
      guard let answer else { return }
      self.answer = nil
      operation = nil
      timer?.cancel()
      timer = nil
      answer(outcome)
    }
  }

  private func look() {
    lock.lock()
    let due = min(signOfLife + quiet, last)
    lock.unlock()
    guard due > .now() else {
      let silent = operation
      end(.failure(Silent()))
      silent?.cancel()
      return
    }
    // Holds on to this until it is over.
    let next = DispatchWorkItem { [self] in
      let slept = DispatchTime.now().uptimeNanoseconds - min(due, .now()).uptimeNanoseconds
      if slept > Self.oversleep {
        isAlive()
        last = last + .nanoseconds(Int(slept))
      }
      look()
    }
    timer = next
    DispatchQueue.main.asyncAfter(deadline: due, execute: next)
  }
}
