import 'dart:collection';

import 'package:dart_falconnect/src/engine/sockets/socket_connector.dart';
import 'package:dart_falconnect/src/src.dart';
import 'package:web_socket_channel/status.dart' as status;

/// Abstract WebSocket client: a connection state machine with reconnect,
/// interceptor support, and reactive response streaming.
///
/// Subclasses must implement [setupConfig] to configure [SocketOptions].
/// Override [setupInterceptors] to add [SocketInterceptor] instances. The
/// first [request] or [connect] opens the connection.
///
/// A connection that drops, or fails to open, for any reason other than
/// [close] reconnects with backoff, up to `retryLimit` attempts per outage.
/// The limit resets on every successful connect. Reconnects resend the last
/// request. When the limit runs out the state is
/// [SocketConnectionState.disconnected] and the next [request] or [connect]
/// starts afresh. A pin or configuration failure is never retried; a
/// handshake slower than `connectTimeout` is.
///
/// A throwing interceptor never stops the client: its error goes to the
/// current zone's uncaught-error handler.
abstract class SocketClient implements RequestSocketService {
  /// Creates a [SocketClient] connected to [baseUrl].
  ///
  /// Calls [setupConfig] with the default options, then [setupInterceptors]
  /// with the empty interceptor list.
  ///
  /// [ioAdapter] pins certificates and sets the proxy of the handshake on
  /// dart:io; the web ignores it. It throws an [ArgumentError] when
  /// malformed. [backoff] spaces reconnect attempts; the default is
  /// exponential from 500 ms, capped at 30 s.
  new(String baseUrl, {IoAdapterConfig? ioAdapter, Backoff? backoff})
    : _ioAdapter = ioAdapter?..validate(),
      _backoff =
          backoff ?? Backoff.exponential(initial: _defaultBackoffInitial),
      _options = SocketOptions(uri: baseUrl) {
    interceptors = SocketInterceptors();
    setupConfig(_options);
    setupInterceptors(interceptors);
  }

  // MARK: - Properties

  /// Diagnostic tag for this client.
  static const TAG = 'SocketChannel';

  /// Most callers [connect] and [request] queue while no connection is up;
  /// one past it throws a [StateError].
  static const maxQueuedRequests = 1000;

  static const _defaultBackoffInitial = Duration(milliseconds: 500);
  static const _pingFrame = 'ping';

  final IoAdapterConfig? _ioAdapter;
  final Backoff _backoff;
  final _responses = PublishSubject<SocketResponse>();
  final _binaryResponses = PublishSubject<BinarySocketResponse>();
  final _states = StreamController<SocketConnectionState>.broadcast();
  final _waiters = Queue<_Waiter>();

  SocketOptions _options;
  SocketConnectionState _state = SocketConnectionState.disconnected;
  WebSocketChannel? _channel;
  // Cancelled by `_shutdown`, which receives it as an argument.
  // ignore: cancel_subscriptions
  StreamSubscription<Object?>? _subscription;
  Timer? _backoffTimer;
  Timer? _handshakeTimer;
  bool _closed = false;
  bool _outage = false;
  int _reconnectAttempts = 0;

  /// Identifies the connection attempt whose events still count.
  int _generation = 0;

  /// The ordered list of interceptors applied to every socket event.
  late final SocketInterceptors interceptors;

  /// The connection state now.
  SocketConnectionState get state => _state;

  /// Every change of [state], in order; the current state is not replayed.
  Stream<SocketConnectionState> get connectionStates => _states.stream;

  /// Current [SocketOptions]; `data` holds the last request body.
  SocketOptions get options => _options;

  /// Binary frames, which the text streams never carry.
  ///
  /// Interceptors do not see them.
  Stream<BinarySocketResponse> get binaryResponses => _binaryResponses.stream;

  // MARK: - Setup

  /// Configures [SocketOptions] for this client before the first connection.
  ///
  /// Override to set the URI, protocol, retry limit, and other options.
  void setupConfig(SocketOptions configs);

  /// Registers interceptors on [interceptors] before the first connection.
  ///
  /// The default implementation is a no-op; override to add interceptors.
  void setupInterceptors(SocketInterceptors interceptors) {}

  // MARK: - Public Methods

  @override
  Future<void> connect() async {
    _ensureOpen();
    if (_isUp) return;
    await _wait(_Waiter());
  }

  /// Sends [body] once the connection is up, in call order.
  ///
  /// Sends at once when connected; otherwise waits for the connection,
  /// starting one when idle. Completes when [body] is written; fails with a
  /// `SocketClientException` when the connection cannot be made, and with a
  /// [StateError] when [close] comes first or [maxQueuedRequests] callers
  /// already wait.
  @override
  Future<void> request(String body) async {
    _ensureOpen();
    if (_isUp) {
      _options = _options.copyWith(data: body);
      _send(body);
      return;
    }
    _ensureRoom();
    _options = _options.copyWith(data: body);
    await _wait(_Waiter(body));
  }

  /// Ends the connection for good: stops reconnects, closes the socket, and
  /// clears `options.data`.
  ///
  /// Waiting requests fail with a [StateError] and the streams complete.
  /// Calling it again does nothing.
  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final wasUp = _isUp;
    _generation++;
    _backoffTimer?.cancel();
    _backoffTimer = null;
    _handshakeTimer?.cancel();
    _handshakeTimer = null;
    _options = _options.copyWith(clearData: true);
    _failWaiters(StateError('The SocketClient is closed'));
    final channel = _channel;
    final subscription = _subscription;
    _channel = null;
    _subscription = null;
    if (_state != SocketConnectionState.disconnected) {
      _transition(SocketConnectionState.disconnecting);
    }
    if (channel != null) {
      // A channel still in its handshake closes once it opens, which may
      // never happen; waiting for it would hang this call.
      final shutdown = _shutdown(channel, subscription);
      if (wasUp) {
        await shutdown;
      } else {
        unawaited(shutdown);
      }
    }
    _transition(SocketConnectionState.disconnected);
    unawaited(_responses.close());
    unawaited(_binaryResponses.close());
    unawaited(_states.close());
  }

  @override
  Stream<T> getResponseStream<T>({
    bool Function(SocketResponse response)? filter,
    required T Function(SocketResponse response) converter,
  }) => _responses.stream.where(filter ?? (data) => true).asyncMap(converter);

  @override
  Stream<SocketResponse> getRawStream({
    bool Function(SocketResponse response)? filter,
  }) => _responses.stream.where(filter ?? (data) => true);

  /// Sends a `ping` text frame when connected; otherwise connects.
  ///
  /// Waits for a connection already in progress. Throws a [StateError]
  /// after [close].
  Future<void> checkConnection() async {
    _ensureOpen();
    if (_isUp) {
      _channel?.sink.add(_pingFrame);
      return;
    }
    await connect();
  }

  // MARK: - Connection State Machine

  bool get _isUp =>
      _state == SocketConnectionState.connected ||
      _state == SocketConnectionState.reconnected;

  void _ensureOpen() {
    if (_closed) throw StateError('The SocketClient is closed');
  }

  void _ensureRoom() {
    if (_waiters.length >= maxQueuedRequests) {
      throw StateError(
        'More than $maxQueuedRequests callers wait for the connection',
      );
    }
  }

  Future<void> _wait(_Waiter waiter) {
    _ensureRoom();
    _waiters.add(waiter);
    final done = waiter.done.future;
    if (_state == SocketConnectionState.disconnected) {
      _outage = false;
      _reconnectAttempts = 0;
      _attempt();
    }
    return done;
  }

  void _transition(SocketConnectionState next) {
    if (_state == next || _states.isClosed) return;
    _state = next;
    _states.add(next);
  }

  void _attempt() {
    final generation = ++_generation;
    _transition(
      _outage
          ? SocketConnectionState.reconnecting
          : SocketConnectionState.connecting,
    );
    try {
      final uri = Uri.parse(_options.uri);
      if ((!uri.isScheme('ws') && !uri.isScheme('wss')) || uri.host.isEmpty) {
        throw ArgumentError.value(
          _options.uri,
          'uri',
          'must be a ws or wss URL with a host',
        );
      }
      final timeout = _options.connectTimeout;
      if (timeout <= Duration.zero) {
        throw ArgumentError.value(
          timeout,
          'connectTimeout',
          'must be positive',
        );
      }
      final channel = connectSocket(
        uri,
        protocol: _options.protocol,
        ioAdapter: _ioAdapter,
        connectTimeout: timeout,
      );
      _channel = channel;
      _handshakeTimer = Timer(
        timeout,
        () => _onLost(
          generation,
          TimeoutException('The handshake took too long', timeout),
          null,
        ),
      );
      _subscription = channel.stream.listen(
        (frame) => _onFrame(generation, frame),
        onError: (Object error, StackTrace stackTrace) =>
            _onLost(generation, error, stackTrace),
        onDone: () => _onLost(generation, null, null),
      );
      unawaited(
        channel.ready.then<void>(
          (_) => _onReady(generation),
          onError: (Object error, StackTrace stackTrace) =>
              _onLost(generation, error, stackTrace),
        ),
      );
    } on Object catch (error, stackTrace) {
      _onLost(generation, error, stackTrace);
    }
  }

  void _onReady(int generation) {
    if (generation != _generation) return;
    _handshakeTimer?.cancel();
    final wasOutage = _outage;
    _outage = false;
    _reconnectAttempts = 0;
    _options = _options.copyWith(protocol: _channel?.protocol);
    _transition(
      wasOutage
          ? SocketConnectionState.reconnected
          : SocketConnectionState.connected,
    );
    _flush();
  }

  /// Sends the waiting bodies in order, or the last request when none waits.
  void _flush() {
    final resend = _waiters.any((waiter) => waiter.body != null)
        ? null
        : _options.data;
    if (resend != null) _send(resend);
    while (_waiters.isNotEmpty) {
      final waiter = _waiters.removeFirst();
      final body = waiter.body;
      if (body != null) _send(body);
      waiter.done.complete();
    }
  }

  void _onFrame(int generation, Object? frame) {
    if (generation != _generation) return;
    switch (frame) {
      case final String text:
        final response = SocketResponse(
          data: text,
          requestOptions: _options.copyWith(),
        );
        _executeInterceptorOnResponse(response: response);
        _responses.add(response);
      case final List<int> bytes:
        _binaryResponses.add(
          BinarySocketResponse(
            data: bytes,
            requestOptions: _options.copyWith(),
          ),
        );
    }
  }

  void _onLost(int generation, Object? error, StackTrace? stackTrace) {
    if (generation != _generation) return;
    _generation++;
    _handshakeTimer?.cancel();
    final channel = _channel;
    final subscription = _subscription;
    _channel = null;
    _subscription = null;
    final closeCode = channel?.closeCode;
    if (channel != null) unawaited(_shutdown(channel, subscription));
    final cause = error is WebSocketChannelException
        ? error.inner ?? error
        : error;
    final limit = _options.retryLimit;
    if (_isRetryable(cause) && _reconnectAttempts < limit) {
      final Duration delay;
      try {
        delay = _backoff.delay(_reconnectAttempts + 1);
      } on Object catch (error, trace) {
        _giveUp(error, trace, closeCode);
        return;
      }
      _reconnectAttempts++;
      _outage = true;
      _transition(SocketConnectionState.reconnecting);
      _backoffTimer = Timer(delay, _attempt);
      _executeInterceptorOnError(
        exception: SocketRetryException(
          retryCount: limit - _reconnectAttempts + 1,
          message: _lostMessage(closeCode),
          exception: cause,
          stackTrace: stackTrace,
        ),
      );
    } else {
      _giveUp(cause, stackTrace, closeCode);
    }
  }

  /// A pin mismatch or a malformed URL fails the same way on every try.
  bool _isRetryable(Object? cause) =>
      cause is! CertificatePinningException &&
      cause is! ArgumentError &&
      cause is! FormatException;

  String _lostMessage(int? closeCode) => closeCode == null
      ? 'The connection failed'
      : 'The server closed the connection with code $closeCode';

  void _giveUp(Object? cause, StackTrace? stackTrace, int? closeCode) {
    _outage = false;
    _reconnectAttempts = 0;
    final exception = SocketClientException(
      message: '${_lostMessage(closeCode)}; it was not re-established',
      exception: cause,
      stackTrace: stackTrace,
    );
    _transition(SocketConnectionState.disconnected);
    _responses.addError(exception, stackTrace);
    _failWaiters(exception, stackTrace);
    _executeInterceptorOnError(exception: exception);
  }

  void _failWaiters(Object error, [StackTrace? stackTrace]) {
    final waiters = _waiters.toList();
    _waiters.clear();
    for (final waiter in waiters) {
      waiter.done.completeError(error, stackTrace);
    }
  }

  /// Runs the interceptors, then writes [body].
  void _send(String body) {
    _executeInterceptorOnRequest(options: _options.copyWith(data: body));
    _channel?.sink.add(body);
  }

  /// Closes [channel] and its [subscription], for a connection that is over.
  Future<void> _shutdown(
    WebSocketChannel channel,
    StreamSubscription<Object?>? subscription,
  ) async {
    // A channel that never opened or that the peer closed has nothing left
    // to release, and closing it again can throw.
    try {
      await channel.sink.close(status.normalClosure);
    } on Object {
      // Nothing to release.
    }
    await subscription?.cancel();
  }

  // MARK: - Interceptors

  void _executeInterceptorOnRequest({required SocketOptions options}) =>
      _intercept((interceptor) => interceptor.onRequest(options));

  void _executeInterceptorOnResponse({required SocketResponse response}) =>
      _intercept((interceptor) => interceptor.onResponse(response));

  void _executeInterceptorOnError({required SocketClientException exception}) =>
      _intercept(
        (interceptor) => interceptor.onError(exception, _options.copyWith()),
      );

  /// Calls [call] on each interceptor; a throw goes to the zone's uncaught
  /// handler so it cannot abort a state change or skip the others.
  void _intercept(void Function(SocketInterceptor interceptor) call) {
    for (final interceptor in interceptors) {
      try {
        call(interceptor);
      } on Object catch (error, stackTrace) {
        Zone.current.handleUncaughtError(error, stackTrace);
      }
    }
  }
}

/// A caller waiting for the connection, with the body it wants sent.
class _Waiter {
  new([this.body]);

  final String? body;
  final done = Completer<void>();
}
