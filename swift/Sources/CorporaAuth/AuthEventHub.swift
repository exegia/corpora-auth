import Foundation

actor AuthEventHub {
  private var listeners: [UUID: AsyncStream<AuthChangePayload>.Continuation] = [:]

  func add(_ id: UUID, continuation: AsyncStream<AuthChangePayload>.Continuation) {
    listeners[id] = continuation
  }

  func remove(_ id: UUID) { listeners.removeValue(forKey: id) }

  func publish(_ payload: AuthChangePayload) {
    for listener in listeners.values { listener.yield(payload) }
  }
}
