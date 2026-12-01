import 'package:dart_falconnect/src/src.dart';

/// Contract for a WebSocket client that supports request/response streaming.
///
/// Implementations manage connection lifecycle, outbound requests, and
/// typed inbound response streams.
abstract class RequestSocketService {
  /// Opens the connection, completing once it is up.
  ///
  /// Throws a `SocketClientException` when every attempt failed, and a
  /// [StateError] after [close].
  Future<void> connect();

  /// Sends [body] as a text frame, connecting first when no connection is up.
  ///
  /// Throws a [StateError] after [close].
  Future<void> request(String body);

  /// Closes the connection for good and clears the last request data.
  Future<void> close();

  /// Returns a typed stream of responses matching [filter], converted by
  /// [converter].
  ///
  /// [filter] selects which [SocketResponse] values to forward. [converter]
  /// maps each accepted response to the desired type [T].
  Stream<T> getResponseStream<T>({
    required bool Function(SocketResponse response) filter,
    required T Function(SocketResponse response) converter,
  });

  /// Returns a raw [SocketResponse] stream, optionally narrowed by [filter].
  ///
  /// When [filter] is omitted, all responses are forwarded.
  Stream<SocketResponse> getRawStream({
    bool Function(SocketResponse response)? filter,
  });
}
