import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_falconnect/engine/https/certificate_pinning_exception.dart';
import 'package:dart_falconnect/engine/https/config/http_client_config.dart';
import 'package:dart_falconnect/engine/https/config/io_adapter_config.dart';
import 'package:dart_falconnect/engine/https/response_too_large_exception.dart';
import 'package:dart_falconnect/src/engine/https/adapter/spki.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// The box dart:io reads from [config].
Object? platformAdapterBox(HttpClientConfig config) => config.ioAdapter;

/// An adapter built from [box], an [IoAdapterConfig].
HttpClientAdapter buildPlatformAdapter(Object box) => PinningIoAdapter(
  box as IoAdapterConfig,
  trustAny: trustsAnyCertificate(box, assertionsEnabled: assertionsEnabled),
);

/// Diagnostics about [config]'s `ioAdapter` box. All of them when
/// [adapterBuilt], else only the connection-limit one.
List<String> adapterDiagnostics(
  HttpClientConfig config, {
  required bool adapterBuilt,
}) {
  final box = config.ioAdapter;
  if (box == null) return const [];
  final messages = <String>[];
  final max = box.maxConnectionsPerHost;
  final concurrency = config.concurrency;
  if (max != null && concurrency != null) {
    final limits = [
      concurrency.perHost,
      ...concurrency.hosts.values,
    ].whereType<int>().where((limit) => limit > max);
    if (limits.isNotEmpty) {
      final highest = limits.reduce((a, b) => a > b ? a : b);
      messages.add(
        '[ioAdapter] maxConnectionsPerHost $max is below the concurrency '
        'limit $highest: requests past $max wait inside HttpClient and '
        'count toward connectTimeout',
      );
    }
  }
  if (!adapterBuilt) return messages;
  if (trustsAnyCertificate(box, assertionsEnabled: assertionsEnabled)) {
    messages.add(
      '[ioAdapter] debugTrustAnyCertificate is in effect: every '
      'certificate chain is trusted',
    );
  }
  // Counted after merging case variants and padded or bare copies of a pin.
  final canonical = _canonicalPins(box.pins);
  for (final MapEntry(key: host, value: pins) in canonical.entries) {
    if (pins.length == 1) {
      messages.add('[ioAdapter] $host has one pin: add a backup pin');
    }
  }
  return messages;
}

/// Whether [box] trusts every certificate chain: only when its switch is
/// on and [assertionsEnabled], so a release build never does.
bool trustsAnyCertificate(
  IoAdapterConfig box, {
  required bool assertionsEnabled,
}) => box.debugTrustAnyCertificate && assertionsEnabled;

/// Whether this process runs with assertions enabled.
bool get assertionsEnabled {
  var enabled = false;
  assert(enabled = true, 'assert runs only when assertions are enabled');
  return enabled;
}

/// A new `HttpClient` configured by [box].
HttpClient createIoHttpClient(IoAdapterConfig box, {required bool trustAny}) {
  final pins = _canonicalPins(box.pins);
  final client = HttpClient()
    ..idleTimeout = box.idleTimeout
    ..maxConnectionsPerHost = box.maxConnectionsPerHost;
  final proxy = box.proxy;
  if (proxy != null || pins.isNotEmpty) {
    client.findProxy = (uri) => findProxyFor(uri, pins, proxy: proxy);
  }
  if (trustAny) {
    client.badCertificateCallback = (certificate, host, port) => true;
  }
  if (pins.isNotEmpty) {
    client.connectionFactory = _PinningConnector(
      pins,
      trustAny: trustAny,
    ).connect;
  }
  return client;
}

/// The `HttpClient.findProxy` answer for [uri] under [pins], which have
/// lowercase hosts. A null [proxy] defers to [environment], or to the
/// process environment when that is null too, as dart:io does.
///
/// A pinned host over plain `http` goes DIRECT, so the connection factory
/// refuses it: through a proxy it would reuse an idle proxy connection,
/// which dart:io takes without calling the factory. A pinned `https` host
/// gets no DIRECT entry, so it fails instead of going around the proxy
/// unseen.
String findProxyFor(
  Uri uri,
  Map<String, Set<String>> pins, {
  String? proxy,
  Map<String, String>? environment,
}) {
  if (pins.containsKey(_pinHost(uri))) {
    if (!uri.isScheme('https')) return 'DIRECT';
    if (proxy != null) return 'PROXY $proxy';
  } else if (proxy != null) {
    return 'PROXY $proxy; DIRECT';
  }
  return HttpClient.findProxyFromEnvironment(uri, environment: environment);
}

/// The host [uri] is pinned under: lowercase, without the trailing dot
/// of a fully qualified name, which reaches the same server.
String _pinHost(Uri uri) {
  final host = uri.host.toLowerCase();
  return host.endsWith('.') ? host.substring(0, host.length - 1) : host;
}

/// [pins] with lowercase hosts and canonical pins; hosts that differ only
/// in case share one set.
Map<String, Set<String>> _canonicalPins(Map<String, Set<String>> pins) {
  final canonical = <String, Set<String>>{};
  for (final MapEntry(key: host, value: hostPins) in pins.entries) {
    canonical
        .putIfAbsent(host.toLowerCase(), () => {})
        .addAll(hostPins.map((pin) => canonicalPin(pin) ?? pin));
  }
  return canonical;
}

/// Opens every connection of a pinned `HttpClient`, and checks the leaf
/// certificate of a pinned host before `HttpClient` writes the request.
class _PinningConnector {
  new(this.pins, {required this.trustAny});

  final Map<String, Set<String>> pins;
  final bool trustAny;

  bool Function(X509Certificate certificate)? get _onBadCertificate =>
      trustAny ? (certificate) => true : null;

  Future<ConnectionTask<Socket>> connect(
    Uri uri,
    String? proxyHost,
    int? proxyPort,
  ) async {
    // HttpClient checks the scheme only while no factory is set.
    if (!uri.isScheme('http') && !uri.isScheme('https')) {
      throw ArgumentError("Unsupported scheme '${uri.scheme}' in URI $uri");
    }
    final host = _pinHost(uri);
    final expected = pins[host];
    final secure = uri.isScheme('https');
    if (expected == null) {
      if (proxyHost != null) {
        // HttpClient runs the CONNECT tunnel and its TLS itself.
        return Socket.startConnect(proxyHost, proxyPort!);
      }
      return secure
          ? SecureSocket.startConnect(
              uri.host,
              uri.port,
              onBadCertificate: _onBadCertificate,
            )
          : Socket.startConnect(uri.host, uri.port);
    }
    if (proxyHost != null || !secure) {
      throw CertificatePinningException(
        host: host,
        failure: proxyHost != null ? PinFailure.proxied : PinFailure.plainHttp,
        expected: expected,
      );
    }
    final task = await SecureSocket.startConnect(
      uri.host,
      uri.port,
      onBadCertificate: _onBadCertificate,
    );
    return ConnectionTask.fromSocket(
      task.socket.then((socket) => _check(socket, host, expected)),
      task.cancel,
    );
  }

  /// [socket] when its leaf certificate matches one of [expected];
  /// otherwise destroys it, before any request byte is written, and
  /// throws [CertificatePinningException].
  SecureSocket _check(SecureSocket socket, String host, Set<String> expected) {
    final certificate = socket.peerCertificate;
    String? presented;
    if (certificate != null) {
      try {
        presented = spkiPin(certificate.der);
      } on FormatException {
        presented = null;
      }
    }
    if (presented != null && expected.contains(presented)) return socket;
    socket.destroy();
    throw CertificatePinningException(
      host: host,
      failure: presented == null
          ? PinFailure.unreadableCertificate
          : PinFailure.mismatch,
      expected: expected,
      presented: presented,
    );
  }
}

/// dio's `IOHttpClientAdapter` on an `HttpClient` from
/// [createIoHttpClient], reporting a pin failure as a `badCertificate`
/// `DioException`, which `RetryInterceptor` never retries, and a body past
/// `maxResponseBytes` as a `badResponse` one.
class PinningIoAdapter implements HttpClientAdapter {
  /// Creates an adapter configured by [box].
  new(IoAdapterConfig box, {required bool trustAny})
    : _maxResponseBytes = box.maxResponseBytes,
      _inner = IOHttpClientAdapter(
        createHttpClient: () => createIoHttpClient(box, trustAny: trustAny),
      );

  final IOHttpClientAdapter _inner;
  final int? _maxResponseBytes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    try {
      final body = await _inner.fetch(options, requestStream, cancelFuture);
      final limit = _maxResponseBytes;
      if (limit != null) {
        body.stream = _capped(body, body.stream, options, limit);
      }
      return body;
    } on CertificatePinningException catch (error, stackTrace) {
      throw DioException.badCertificate(
        requestOptions: options,
        error: error,
      ).copyWith(stackTrace: stackTrace);
    }
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

/// The chunks of [source], [body]'s own stream after dart:io decompressed
/// it, until their total passes [limit]: then the stream fails and the
/// subscription to [source] is cancelled, which closes the connection.
Stream<Uint8List> _capped(
  ResponseBody body,
  Stream<Uint8List> source,
  RequestOptions options,
  int limit,
) async* {
  var total = 0;
  await for (final chunk in source) {
    total += chunk.length;
    if (total > limit) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response<void>(
          requestOptions: options,
          statusCode: body.statusCode,
          headers: Headers.fromMap(body.headers),
        ),
        error: ResponseTooLargeException(limit: limit),
        message: 'The response body passed $limit bytes.',
      );
    }
    yield chunk;
  }
}
