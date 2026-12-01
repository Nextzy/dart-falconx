/// The connection state of a `SocketClient`.
enum SocketConnectionState {
  /// The first connection attempt of a fresh start is in flight.
  connecting,

  /// A fresh start reached the server.
  connected,

  /// An attempt after a failure is in flight, or waits out its backoff.
  reconnecting,

  /// A reconnect attempt reached the server.
  reconnected,

  /// `close` is shutting the connection down.
  disconnecting,

  /// No connection and no attempt: never started, retries exhausted, or
  /// closed.
  disconnected,
}
