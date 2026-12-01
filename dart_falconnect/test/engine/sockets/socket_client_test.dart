@TestOn('vm')
library;

import 'dart:io';

import 'package:dart_falconnect/dart_falconnect.dart';
import 'package:dart_falmodel/dart_falmodel.dart';
import 'package:dart_faltool/dart_faltool.dart';
import 'package:test/test.dart';

import '../../fixtures/localhost_certificate.dart';

const _wrongPin = 'sha256/AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
const _fastBackoff = Backoff.fixed(Duration(milliseconds: 20));

class _ThrowingBackoff implements Backoff {
  const new();

  @override
  Duration delay(int attempt) => throw StateError('no delay');
}

/// A loopback WebSocket server that echoes text frames and counts the
/// upgrade requests it receives, so a test can drop, refuse, or answer.
class _Server {
  new _(this._http) {
    _http.listen(_handle);
  }

  static Future<_Server> plain() async =>
      _Server._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  static Future<_Server> secure() async {
    final context = SecurityContext()
      ..useCertificateChain('test/fixtures/localhost.crt.pem')
      ..usePrivateKey('test/fixtures/localhost.key.pem');
    return _Server._(
      await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, context),
    );
  }

  final HttpServer _http;
  final List<WebSocket> sockets = [];
  final List<String> received = [];
  int attempts = 0;

  /// Answers every upgrade request with 503 while true.
  bool rejecting = false;

  String url({String scheme = 'ws'}) => '$scheme://localhost:${_http.port}/ws';

  Future<void> _handle(HttpRequest request) async {
    attempts++;
    if (rejecting) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }
    final socket = await WebSocketTransformer.upgrade(request);
    sockets.add(socket);
    socket.listen((message) {
      if (message is! String) return;
      received.add(message);
      socket.add(message);
    });
  }

  Future<void> close() => _http.close(force: true);
}

class _Recorder extends SocketInterceptor {
  final List<SocketClientException> errors = [];

  @override
  void onRequest(SocketOptions options) {}

  @override
  void onResponse(SocketResponse response) {}

  @override
  void onError(SocketClientException err, SocketOptions options) =>
      errors.add(err);
}

class _Client extends SocketClient {
  new(
    super.baseUrl, {
    this.retryLimit = 3,
    this.connectTimeout = const Duration(seconds: 30),
    this.extraInterceptors = const [],
    super.backoff = _fastBackoff,
    super.ioAdapter,
  });

  final int retryLimit;
  final Duration connectTimeout;
  final List<SocketInterceptor> extraInterceptors;
  final recorder = _Recorder();

  @override
  void setupConfig(SocketOptions configs) => configs
    ..retryLimit = retryLimit
    ..connectTimeout = connectTimeout;

  @override
  void setupInterceptors(SocketInterceptors interceptors) {
    interceptors.add(recorder);
    extraInterceptors.forEach(interceptors.add);
  }
}

class _Thrower extends SocketInterceptor {
  @override
  void onRequest(SocketOptions options) => throw StateError('request');

  @override
  void onResponse(SocketResponse response) => throw StateError('response');

  @override
  void onError(SocketClientException err, SocketOptions options) =>
      throw StateError('error');
}

Future<void> _eventually(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('condition never held');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<void> _reach(SocketClient client, SocketConnectionState wanted) =>
    client.state == wanted
    ? Future.value()
    : client.connectionStates.firstWhere((state) => state == wanted);

void main() {
  late _Server server;
  late _Client client;
  late List<SocketConnectionState> states;

  _Client open(
    String url, {
    int retryLimit = 3,
    Backoff backoff = _fastBackoff,
    Duration connectTimeout = const Duration(seconds: 30),
    List<SocketInterceptor> extraInterceptors = const [],
    IoAdapterConfig? ioAdapter,
  }) {
    client = _Client(
      url,
      retryLimit: retryLimit,
      connectTimeout: connectTimeout,
      extraInterceptors: extraInterceptors,
      backoff: backoff,
      ioAdapter: ioAdapter,
    );
    states = [];
    client.connectionStates.listen(states.add);
    return client;
  }

  setUp(() async {
    server = await _Server.plain();
    open(server.url());
  });

  tearDown(() async {
    await client.close();
    await server.close();
  });

  test('first request connects and the echo arrives', () async {
    final echo = client.getRawStream().first;

    await client.request('hello');

    expect((await echo).data, 'hello');
    expect(states, [
      SocketConnectionState.connecting,
      SocketConnectionState.connected,
    ]);
  });

  for (final code in [
    WebSocketStatus.internalServerError,
    WebSocketStatus.normalClosure,
  ]) {
    test('server close $code reconnects and resends the last data', () async {
      await client.request('subscribe');
      await _eventually(() => server.received.length == 1);

      await server.sockets.single.close(code);
      await _eventually(() => server.received.length == 2);

      expect(server.received, ['subscribe', 'subscribe']);
      await _reach(client, SocketConnectionState.reconnected);
      expect(states, [
        SocketConnectionState.connecting,
        SocketConnectionState.connected,
        SocketConnectionState.reconnecting,
        SocketConnectionState.reconnected,
      ]);
    });
  }

  test('the retry budget resets on each connect', () async {
    open(server.url(), retryLimit: 1);
    await client.connect();

    for (var drops = 1; drops <= 2; drops++) {
      await server.sockets.last.close(WebSocketStatus.goingAway);
      await _eventually(
        () =>
            server.sockets.length == drops + 1 &&
            client.state == SocketConnectionState.reconnected,
      );
    }
  });

  test('request while connecting waits, then sends in order', () async {
    final first = client.request('a');
    final second = client.request('b');
    expect(client.state, SocketConnectionState.connecting);

    await Future.wait([first, second]);

    await _eventually(() => server.received.length == 2);
    expect(server.received, ['a', 'b']);
  });

  test(
    'exhausted retries end in disconnected; next request is fresh',
    () async {
      open(server.url(), retryLimit: 2);
      server.rejecting = true;

      await expectLater(
        client.request('x'),
        throwsA(isA<SocketClientException>()),
      );

      expect(client.state, SocketConnectionState.disconnected);
      expect(server.attempts, 3);
      expect(client.recorder.errors.map((e) => e.runtimeType), [
        SocketRetryException,
        SocketRetryException,
        SocketClientException,
      ]);
      expect(
        client.recorder.errors.whereType<SocketRetryException>().map(
          (e) => e.retryCount,
        ),
        [2, 1],
      );

      server.rejecting = false;
      await client.request('again');

      expect(client.state, SocketConnectionState.connected);
      expect(states.skip(states.length - 3), [
        SocketConnectionState.disconnected,
        SocketConnectionState.connecting,
        SocketConnectionState.connected,
      ]);
    },
  );

  for (final pinned in [false, true]) {
    test('a handshake that never answers times out, is retried, and leaks '
        'no socket (pinned: $pinned)', () async {
      final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final held = <Socket>[];
      final closed = <Future<void>>[];
      silent.listen((socket) {
        held.add(socket);
        closed.add(
          socket.drain<void>().then<void>((_) {}, onError: (Object _) {}),
        );
      });
      open(
        'ws://localhost:${silent.port}/ws',
        retryLimit: 2,
        connectTimeout: const Duration(milliseconds: 100),
        ioAdapter: pinned
            ? const IoAdapterConfig(maxConnectionsPerHost: 5)
            : null,
      );

      await expectLater(
        client.connect(),
        throwsA(
          isA<SocketClientException>().having(
            (e) => e.exception,
            'exception',
            isA<TimeoutException>(),
          ),
        ),
      );

      expect(held, hasLength(3));
      expect(client.state, SocketConnectionState.disconnected);
      // Every attempt's socket ends on its own: the server never closes one.
      await Future.wait(closed).timeout(const Duration(seconds: 2));
      await silent.close();
    });
  }

  for (final uri in ['ws:///ws', 'ws://:8080/ws']) {
    test('$uri fails at once and leaves no timer behind', () async {
      final uncaught = <Object>[];
      await runZonedGuarded(() async {
        open(uri, connectTimeout: const Duration(milliseconds: 100));

        await expectLater(
          client.connect(),
          throwsA(
            isA<SocketClientException>().having(
              (e) => e.exception,
              'exception',
              isA<ArgumentError>(),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }, (error, stackTrace) => uncaught.add(error));

      expect(uncaught, isEmpty);
      expect(client.recorder.errors, hasLength(1));
      expect(client.state, SocketConnectionState.disconnected);
    });
  }

  test('a connectTimeout that is not positive fails at once', () async {
    open(server.url(), connectTimeout: Duration.zero);

    await expectLater(
      client.connect(),
      throwsA(
        isA<SocketClientException>().having(
          (e) => e.exception,
          'exception',
          isA<ArgumentError>(),
        ),
      ),
    );

    expect(client.recorder.errors, hasLength(1));
    expect(server.attempts, 0);
  });

  for (final (uri, cause) in [
    ('https://localhost/ws', isA<ArgumentError>()),
    ('ws://localhost:abc/ws', isA<FormatException>()),
  ]) {
    test('$uri fails at once without a retry', () async {
      open(uri);

      await expectLater(
        client.connect(),
        throwsA(
          isA<SocketClientException>().having(
            (e) => e.exception,
            'exception',
            cause,
          ),
        ),
      );

      expect(client.recorder.errors, hasLength(1));
      expect(client.state, SocketConnectionState.disconnected);
    });
  }

  test(
    'a throwing interceptor is reported and never stops the client',
    () async {
      final uncaught = <Object>[];
      await runZonedGuarded(() async {
        open(server.url(), extraInterceptors: [_Thrower()]);
        final echo = client.getRawStream().first;

        await client.request('x');
        expect((await echo).data, 'x');
        await server.sockets.single.close(WebSocketStatus.goingAway);
        await _eventually(
          () =>
              server.sockets.length == 2 &&
              client.state == SocketConnectionState.reconnected,
        );
      }, (error, stackTrace) => uncaught.add(error));

      expect(uncaught, everyElement(isA<StateError>()));
      expect(
        uncaught.map((e) => '$e'),
        containsAll([
          contains('request'),
          contains('response'),
          contains('error'),
        ]),
      );
    },
  );

  test('requests past the queue cap throw and leave the data alone', () async {
    open(server.url(), backoff: const Backoff.fixed(Duration(minutes: 1)));
    server.rejecting = true;
    final queued = [
      for (var i = 0; i < SocketClient.maxQueuedRequests; i++)
        client
            .request('q$i')
            .then<Object?>((_) => null, onError: (Object error) => error),
    ];

    await expectLater(client.request('over'), throwsStateError);

    expect(client.options.data, 'q${SocketClient.maxQueuedRequests - 1}');
    await client.close();
    expect(await Future.wait(queued), everyElement(isA<StateError>()));
  });

  test('close during backoff stops all reconnects', () async {
    open(
      server.url(),
      retryLimit: 5,
      backoff: const Backoff.fixed(Duration(milliseconds: 100)),
    );
    server.rejecting = true;
    final queued = expectLater(client.request('q'), throwsStateError);
    await _reach(client, SocketConnectionState.reconnecting);

    await client.close();
    await queued;
    final attempts = server.attempts;
    await Future<void>.delayed(const Duration(milliseconds: 250));

    expect(server.attempts, attempts);
    expect(client.state, SocketConnectionState.disconnected);
  });

  test('a backoff that throws gives up instead of hanging', () async {
    open(server.url(), backoff: const _ThrowingBackoff());
    server.rejecting = true;
    final queued = expectLater(
      client.request('q'),
      throwsA(
        isA<SocketClientException>().having(
          (e) => e.exception,
          'cause',
          isA<StateError>(),
        ),
      ),
    );

    await queued.timeout(const Duration(seconds: 5));

    expect(client.state, SocketConnectionState.disconnected);
  });

  test('close completes while the handshake never answers', () async {
    final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final held = <Socket>[];
    silent.listen(held.add);
    open('ws://localhost:${silent.port}/ws');
    final connecting = expectLater(client.connect(), throwsStateError);
    await _eventually(() => held.isNotEmpty);

    await client.close().timeout(const Duration(seconds: 2));

    await connecting;
    for (final socket in held) {
      socket.destroy();
    }
    await silent.close();
  });

  test('close is final, releases the socket, and clears the data', () async {
    await client.request('x');
    await _eventually(() => server.sockets.length == 1);

    await client.close();
    await client.close();

    await server.sockets.single.done.timeout(const Duration(seconds: 2));
    expect(client.options.data, isNull);
    expect(client.state, SocketConnectionState.disconnected);
    expect(states.skip(2), [
      SocketConnectionState.disconnecting,
      SocketConnectionState.disconnected,
    ]);
    await expectLater(client.request('y'), throwsStateError);
    await expectLater(client.connect(), throwsStateError);
    await expectLater(client.checkConnection(), throwsStateError);
  });

  test('binary frame goes to binaryResponses', () async {
    await client.connect();
    await _eventually(() => server.sockets.length == 1);
    final texts = <String>[];
    client.getRawStream().listen((response) => texts.add(response.data));
    final binary = client.binaryResponses.first;

    server.sockets.single.add([1, 2, 3]);

    expect((await binary).data, [1, 2, 3]);
    expect(texts, isEmpty);
  });

  group('checkConnection', () {
    test('pings while connected', () async {
      await client.connect();

      await client.checkConnection();

      await _eventually(() => server.received.contains('ping'));
    });

    test('reconnects when disconnected', () async {
      open(server.url(), retryLimit: 0);
      server.rejecting = true;
      await expectLater(
        client.connect(),
        throwsA(isA<SocketClientException>()),
      );
      expect(client.state, SocketConnectionState.disconnected);

      server.rejecting = false;
      await client.checkConnection();

      expect(client.state, SocketConnectionState.connected);
    });
  });

  group('pins', () {
    late _Server tls;

    setUp(() async => tls = await _Server.secure());
    tearDown(() => tls.close());

    IoAdapterConfig pinned(String pin) => IoAdapterConfig(
      pins: {
        'localhost': {pin},
      },
      debugTrustAnyCertificate: true,
    );

    test('a wrong pin fails the handshake without a retry', () async {
      open(tls.url(scheme: 'wss'), ioAdapter: pinned(_wrongPin));

      await expectLater(
        client.connect(),
        throwsA(
          isA<SocketClientException>().having(
            (e) => e.exception,
            'exception',
            isA<CertificatePinningException>(),
          ),
        ),
      );

      expect(states, isNot(contains(SocketConnectionState.connected)));
      expect(client.state, SocketConnectionState.disconnected);
      expect(tls.attempts, 0);
    });

    test('a matching pin connects and the echo arrives', () async {
      open(tls.url(scheme: 'wss'), ioAdapter: pinned(localhostPin));
      final echo = client.getRawStream().first;

      await client.request('secure');

      expect((await echo).data, 'secure');
    });

    test('a malformed ioAdapter throws at construction', () {
      expect(
        () => _Client(
          tls.url(scheme: 'wss'),
          ioAdapter: const IoAdapterConfig(maxConnectionsPerHost: 0),
        ),
        throwsArgumentError,
      );
    });
  });
}
