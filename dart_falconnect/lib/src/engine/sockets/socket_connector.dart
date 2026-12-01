/// Opens the WebSocket channel of a `SocketClient`: through dart:io, where
/// an `IoAdapterConfig` pins certificates, or through the browser socket.
library;

export 'socket_connector_web.dart'
    if (dart.library.io) 'socket_connector_io.dart';
