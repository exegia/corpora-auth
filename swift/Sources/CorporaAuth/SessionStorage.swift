import Foundation
import Supabase

public protocol AuthSessionStore: AuthLocalStorage {}

public struct KeychainSessionStore: AuthSessionStore {
  private let storage: KeychainLocalStorage

  public init(service: String) {
    storage = KeychainLocalStorage(service: "corpora-auth:\(service)")
  }

  public func store(key: String, value: Data) throws { try storage.store(key: key, value: value) }
  public func retrieve(key: String) throws -> Data? { try storage.retrieve(key: key) }
  public func remove(key: String) throws { try storage.remove(key: key) }
}

public final class FileSessionStore: AuthSessionStore, @unchecked Sendable {
  private let directory: URL
  private let lock = NSLock()

  public init(directory: URL) throws {
    guard directory.isFileURL, directory.path.hasPrefix("/") else {
      throw AuthError(kind: .configuration, message: "file session storage requires an absolute file URL")
    }
    self.directory = directory
  }

  public func store(key: String, value: Data) throws {
    try lock.withLock {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try value.write(to: fileURL(key), options: .atomic)
      #if !os(Windows)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL(key).path)
      #endif
    }
  }

  public func retrieve(key: String) throws -> Data? {
    try lock.withLock {
      guard FileManager.default.fileExists(atPath: fileURL(key).path) else { return nil }
      return try Data(contentsOf: fileURL(key))
    }
  }

  public func remove(key: String) throws {
    try lock.withLock {
      let file = fileURL(key)
      if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }
  }

  private func fileURL(_ key: String) -> URL {
    let safeKey = Data(key.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_")
    return directory.appendingPathComponent("auth-\(safeKey).json")
  }
}

/// Supabase reads currentSession from storage, even when persistence is disabled.
/// Keep only this client's session and PKCE state until the client is released.
final class EphemeralSessionStore: AuthSessionStore, @unchecked Sendable {
  private let lock = NSLock()
  private var values: [String: Data] = [:]

  func store(key: String, value: Data) { lock.withLock { values[key] = value } }
  func retrieve(key: String) -> Data? { lock.withLock { values[key] } }
  func remove(key: String) { _ = lock.withLock { values.removeValue(forKey: key) } }
}
