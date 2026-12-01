import 'package:dart_falconnect/engine/https/config/io_adapter_config.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// A channel to [uri] on the platform's own socket, offering [protocol].
///
/// [ioAdapter] and [connectTimeout] are ignored: the browser gives no
/// control over the handshake, so `SocketClient` times it out itself.
WebSocketChannel connectSocket(
  Uri uri, {
  required Duration connectTimeout,
  String? protocol,
  IoAdapterConfig? ioAdapter,
}) => WebSocketChannel.connect(
  uri,
  protocols: protocol == null ? null : [protocol],
);
