import 'dart:async';
import 'dart:io';

import 'package:dart_falconnect/engine/https/config/io_adapter_config.dart';
import 'package:dart_falconnect/src/engine/https/adapter/platform_adapter_io.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// A channel to [uri] over dart:io, offering [protocol].
///
/// Every attempt owns its `HttpClient`: one from [createIoHttpClient] when
/// [ioAdapter] is set, so pins, proxy, and the debug trust switch apply, else
/// a plain one. A handshake past [connectTimeout] fails the channel's `ready`
/// with a `TimeoutException` and aborts the connection by force-closing that
/// client; a socket that still opens late is closed at once.
WebSocketChannel connectSocket(
  Uri uri, {
  required Duration connectTimeout,
  String? protocol,
  IoAdapterConfig? ioAdapter,
}) {
  final client = ioAdapter == null
      ? HttpClient()
      : createIoHttpClient(
          ioAdapter,
          trustAny: trustsAnyCertificate(
            ioAdapter,
            assertionsEnabled: assertionsEnabled,
          ),
        );
  return IOWebSocketChannel(_open(uri, client, connectTimeout, protocol));
}

Future<WebSocket> _open(
  Uri uri,
  HttpClient client,
  Duration connectTimeout,
  String? protocol,
) {
  final result = Completer<WebSocket>();
  Timer? timer;
  var armed = false;
  try {
    final connecting = WebSocket.connect(
      uri.toString(),
      protocols: protocol == null ? null : [protocol],
      customClient: client,
    );
    timer = Timer(connectTimeout, () {
      if (result.isCompleted) return;
      result.completeError(
        TimeoutException('The handshake took too long', connectTimeout),
      );
      client.close(force: true);
    });
    unawaited(
      connecting.then<void>(
        (socket) {
          timer?.cancel();
          if (result.isCompleted) {
            // The attempt already timed out: nothing listens to this socket.
            unawaited(socket.close());
            return;
          }
          result.complete(socket);
          // dart:io leaves a custom client open; the socket no longer needs it.
          client.close();
        },
        onError: (Object error, StackTrace stackTrace) {
          timer?.cancel();
          if (!result.isCompleted) result.completeError(error, stackTrace);
          client.close(force: true);
        },
      ),
    );
    armed = true;
  } finally {
    // Any exit before the handlers above own the cleanup, a synchronous throw
    // from `WebSocket.connect` included, releases the timer and the client.
    if (!armed) {
      timer?.cancel();
      client.close(force: true);
    }
  }
  return result.future;
}
