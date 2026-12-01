import 'dart:async';
import 'dart:math';

import 'package:dart_falconnect/engine/https/config/cache_config.dart';
import 'package:dart_falconnect/src/engine/https/interceptors/cache_cookie_visibility.dart';
import 'package:dart_falconnect/src/engine/https/interceptors/retry_attempts.dart';
import 'package:dart_faltool/dart_faltool.dart' show sha256;
import 'package:dio/dio.dart';
import 'package:dio_cache_interceptor/dio_cache_interceptor.dart';

const String _policyKey = 'dart_falconnect.cache.policy';
const String _forKey = 'dart_falconnect.cache.for';
const String _fallbackKey = 'dart_falconnect.cache.fallback';
const String _revalidatingKey = 'dart_falconnect.cache.revalidating';

const String _setCookie = 'set-cookie';
const String _setCookie2 = 'set-cookie2';
const String _vary = 'vary';
const String _acceptEncoding = 'accept-encoding';

/// The zone key of the [_StoreFailure] one library call records into.
final Object _failureZoneKey = Object();

/// Tells a response answered by [CacheInterceptor] apart from one fetched
/// from the network.
extension FalconCacheHitResponseExtensions on Response<dynamic> {
  /// Whether [CacheInterceptor] answered this response from its store,
  /// without a network round trip, or through [CacheInterceptor.fallback].
  bool get isCacheHit => extra[extraFromNetworkKey] == false;

  /// Whether [CacheInterceptor.fallback] answered this response after the
  /// request failed.
  bool get isCacheFallback => extra[_fallbackKey] == true;
}

/// Per-request cache settings on [RequestOptions].
extension FalconCacheRequestOptionsExtensions on RequestOptions {
  /// Policy for this request; null uses `CacheConfig.policy`, or
  /// [CachePolicy.forceCache] when [cacheFor] is set.
  CachePolicy? get cachePolicy => extra[_policyKey] as CachePolicy?;
  set cachePolicy(CachePolicy? value) => extra = {...extra, _policyKey: value};

  /// Caches this request's response for this long, whatever the server's
  /// headers say, and never answers it from an entry older than this.
  /// Must be positive; applies to `GET` only.
  Duration? get cacheFor => extra[_forKey] as Duration?;
  set cacheFor(Duration? value) =>
      extra = {...extra, _forKey: _checkCacheFor(value)};
}

/// Per-request cache settings on [Options].
extension FalconCacheOptionsExtensions on Options {
  /// Policy for this request; null uses `CacheConfig.policy`, or
  /// [CachePolicy.forceCache] when [cacheFor] is set.
  CachePolicy? get cachePolicy => extra?[_policyKey] as CachePolicy?;
  set cachePolicy(CachePolicy? value) => extra = {...?extra, _policyKey: value};

  /// Caches this request's response for this long, whatever the server's
  /// headers say, and never answers it from an entry older than this.
  /// Must be positive; applies to `GET` only.
  Duration? get cacheFor => extra?[_forKey] as Duration?;
  set cacheFor(Duration? value) =>
      extra = {...?extra, _forKey: _checkCacheFor(value)};
}

Duration? _checkCacheFor(Duration? value) {
  if (value != null && value <= Duration.zero) {
    throw ArgumentError.value(value, 'cacheFor', 'must be positive');
  }
  return value;
}

/// Caches `GET` responses on `dio_cache_interceptor`.
///
/// By default it follows the server's cache headers: it stores what a
/// response marks cacheable, answers from [store] while an entry is fresh,
/// and revalidates a stale entry with `If-None-Match` or
/// `If-Modified-Since`. A request can force caching with `cacheFor`.
///
/// A hit is a new [Response] decoded from stored bytes and bound to the
/// current request; it passes every response interceptor of the chain.
/// Entries are keyed by the URL and the headers of `CacheConfig.keyHeaders`.
/// A streamed request ([ResponseType.stream], as `Dio.download` sends) is
/// never stored or answered from the cache. A store that throws never
/// fails a request: it goes to the network, and its response stays unstored.
///
/// Place it before `ConcurrencyLimitInterceptor`, so a hit takes no slot,
/// and place [fallback] after `RetryInterceptor`.
class CacheInterceptor extends Interceptor {
  /// Creates a cache on [config]; with no `config.store`, entries live in a
  /// new `MemCacheStore` of `config.maxSize` bytes.
  ///
  /// Throws an [ArgumentError] when `config.maxSize` is not positive.
  new({this.config = const CacheConfig(), this.logPrint})
    : store = config.store ?? _memoryStore(config.maxSize);

  /// Policy, key, store, and offline settings. Inside a `BaseHttpClient`,
  /// `config.store` may hold the memory store the client kept from the
  /// previous cache, while the client's `currentConfig.cache.store` stays
  /// null.
  final CacheConfig config;

  /// Prints diagnostics; null prints nothing.
  final void Function(String message)? logPrint;

  /// The store entries live in.
  final CacheStore store;

  /// Answers failed `GET` requests from [store]; place it after
  /// `RetryInterceptor`, so it answers only after the last retry. It passes
  /// every error on unless `hitCacheOnNetworkFailure` or
  /// `hitCacheOnErrorCodes` is set.
  late final Interceptor fallback = _CacheFallback(this);

  late final DioCacheInterceptor _cache = DioCacheInterceptor(
    options: _options(policy: config.policy, maxStale: null),
  );

  /// [store] as the library sees it, recording each error the library
  /// swallows.
  late final CacheStore _reportingStore = store is StreamingCacheStore
      ? _ReportingStreamingStore(store as StreamingCacheStore)
      : _ReportingStore(store);

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_isStream(options)) {
      handler.next(options);
      return;
    }
    // A lookup carries no maxStale: the library would push an entry's
    // deletion back on every hit, and an entry must expire on time.
    var lookup = _requestOptions(options, save: false);
    // A forced lookup returns any entry, however old; one older than the
    // request's lifetime is fetched again and stored anew.
    if (lookup.policy == CachePolicy.forceCache && await _outlived(options)) {
      lookup = _options(policy: CachePolicy.refresh, maxStale: null);
    }
    // A new map: the library writes into extra, which may be unmodifiable.
    options.extra = {...options.extra, extraKey: lookup};
    final failure = _StoreFailure();
    runZoned(
      () => _cache.onRequest(
        options,
        _RevalidatingHandler(
          handler,
          hadConditions: _hasConditions(options),
          onHit: () => _log('Hit for ${_describe(options)}'),
          onNetwork: () => _logStoreFailure(options, failure),
        ),
      ),
      zoneValues: {_failureZoneKey: failure},
    );
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final options = response.requestOptions;
    if (_isStream(options)) {
      handler.next(response);
      return;
    }
    if (_leaksBetweenUsers(response)) {
      _log('Did not store ${_describe(options)}: it may differ per user');
      await _dropEntry(options);
      handler.next(response);
      return;
    }
    options.extra = {
      ...options.extra,
      extraKey: _requestOptions(options, save: true),
    };
    final failure = _StoreFailure();
    runZoned(
      () => _cache.onResponse(
        response,
        _StoringHandler(
          handler,
          onPassOn: () => _logStoreFailure(options, failure),
        ),
      ),
      zoneValues: {_failureZoneKey: failure},
    );
  }

  // The library resolves inside onError, which skips every later error
  // interceptor; the fallback and 304 revalidation live elsewhere.
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) =>
      handler.next(err);

  /// Deletes every entry of [store].
  Future<void> clearCache() => store.clean();

  CacheOptions _options({
    required CachePolicy policy,
    required Duration? maxStale,
  }) => CacheOptions(
    store: _reportingStore,
    policy: policy,
    maxStale: maxStale,
    keyBuilder: _key,
    cipher: config.cipher,
  );

  /// The library options of one request. Only a save carries maxStale, which
  /// the library stamps on the entry it stores.
  CacheOptions _requestOptions(RequestOptions options, {required bool save}) {
    final cacheFor = options.cacheFor;
    return _options(
      policy:
          options.cachePolicy ??
          (cacheFor != null ? CachePolicy.forceCache : config.policy),
      maxStale: save ? cacheFor ?? config.maxStale : null,
    );
  }

  /// [CacheConfig.keyHeaders] lower-cased and trimmed, as the key and the
  /// `Vary` check both read them.
  late final Set<String> _keyNames = {
    for (final name in config.keyHeaders) name.trim().toLowerCase(),
  };

  /// Deletes the entry of [options]; a broken store leaves it, and the
  /// request goes on.
  Future<void> _dropEntry(RequestOptions options) async {
    try {
      await store.delete(_keyOf(options));
    } on Object catch (error) {
      _log('Could not drop ${_describe(options)} after ${error.runtimeType}');
    }
  }

  /// Whether storing [response] could show it to a user it was not meant for:
  /// it sets a cookie, or its `Vary` holds `*` or a header the key lacks. A
  /// `304` stores no new body, so it passes.
  bool _leaksBetweenUsers(Response<dynamic> response) {
    if (response.statusCode == 304) return false;
    final headers = response.headers;
    if (headers[_setCookie] != null || headers[_setCookie2] != null) {
      return true;
    }
    final keyed = {
      for (final name in _keyNames)
        // The browser attaches cookies below Dio, so no key holds them.
        if (cacheSeesCookies || name != 'cookie') name,
      _acceptEncoding,
    };
    return [
      for (final line in headers[_vary] ?? const <String>[])
        for (final name in line.split(','))
          if (name.trim().isNotEmpty) name.trim().toLowerCase(),
    ].any((name) => name == '*' || !keyed.contains(name));
  }

  /// The store key: a digest of the URL and the listed headers the request
  /// carries, so header values such as tokens never sit in a key.
  String _key({required Uri url, Map<String, String>? headers, Object? body}) {
    final values = {
      for (final MapEntry(:key, :value) in (headers ?? const {}).entries)
        key.toLowerCase(): value,
    };
    final names = _keyNames.toList()..sort();
    final input = StringBuffer('$url');
    for (final name in names) {
      final value = values[name];
      if (value != null) input.write('\n$name: $value');
    }
    return sha256.string(input.toString()).hex();
  }

  /// The key of [options], without the conditional headers the library may
  /// have added.
  String _keyOf(RequestOptions options) => _key(
    url: options.uri,
    headers: Map<String, String>.of(options.getFlattenHeaders())
      ..removeWhere((name, _) => conditionalRequestHeaders.contains(name)),
  );

  /// Whether the entry of [options] is older than the request's lifetime,
  /// `cacheFor` or else `CacheConfig.maxStale`. A store that throws answers
  /// false; the library's own lookup then meets the same error.
  Future<bool> _outlived(RequestOptions options) async {
    final lifetime = options.cacheFor ?? config.maxStale;
    if (lifetime == null) return false;
    try {
      final entry = await store.get(_keyOf(options));
      return entry != null &&
          DateTime.now().difference(entry.responseDate) > lifetime;
    } on Object {
      return false;
    }
  }

  /// Answers [err] from [store], or returns null to pass it on.
  Future<Response<dynamic>?> _fallbackFor(DioException err) async {
    final options = err.requestOptions;
    if (err.type == DioExceptionType.cancel ||
        (options.cancelToken?.isCancelled ?? false) ||
        options.method.toUpperCase() != 'GET' ||
        _requestOptions(options, save: false).policy == CachePolicy.noCache) {
      return null;
    }
    final status = err.response?.statusCode;
    final allowed = status == null
        ? config.hitCacheOnNetworkFailure
        : config.hitCacheOnErrorCodes.contains(status);
    if (!allowed) return null;
    try {
      final entry = await store.get(_keyOf(options));
      if (entry == null || entry.isStaled()) return null;
      final full = await entry.readContent(
        _options(policy: config.policy, maxStale: null),
        readHeaders: true,
        readBody: true,
      );
      final response = full.toResponse(options);
      response.extra[_fallbackKey] = true;
      _log(
        'Answered ${_describe(options)} from the cache after '
        '${status ?? err.type.name}',
      );
      return response;
      // A broken store must not replace the request's own error.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      return null;
    }
  }

  /// The library's default per-entry limit. The memory store also needs an
  /// entry limit of at most a fifth of its total size.
  static const int _maxEntrySize = 512000;

  static MemCacheStore _memoryStore(int maxSize) {
    if (maxSize <= 0) {
      throw ArgumentError.value(maxSize, 'maxSize', 'must be positive');
    }
    return MemCacheStore(
      maxSize: maxSize,
      maxEntrySize: min(_maxEntrySize, maxSize ~/ 5),
    );
  }

  // The query may hold a secret, so diagnostics never print it.
  static String _describe(RequestOptions options) =>
      '${options.method} ${options.uri.host}${options.uri.path}';

  // The library can neither store nor serve a stream, and fails the request
  // when it tries, so a streamed request passes untouched.
  static bool _isStream(RequestOptions options) =>
      options.responseType == ResponseType.stream;

  static bool _hasConditions(RequestOptions options) =>
      conditionalRequestHeaders.any(options.headers.containsKey);

  void _log(String message) => logPrint?.call('[CacheInterceptor] $message');

  // The error's text may quote the request, so only its type is printed.
  void _logStoreFailure(RequestOptions options, _StoreFailure failure) {
    final error = failure.error;
    if (error == null) return;
    _log(
      'Skipped the cache for ${_describe(options)} after ${error.runtimeType}',
    );
  }
}

/// The first store error of one library call. The library swallows store
/// errors and carries on without the cache, so only the store sees them.
class _StoreFailure {
  Object? error;
}

/// Forwards to [_inner], recording each error in the [_StoreFailure] of the
/// current zone before rethrowing it.
class _ReportingStore implements CacheStore {
  new(this._inner);

  final CacheStore _inner;

  Future<T> _watch<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on Object catch (error) {
      (Zone.current[_failureZoneKey] as _StoreFailure?)?.error ??= error;
      rethrow;
    }
  }

  @override
  Future<bool> exists(String key) => _watch(() => _inner.exists(key));

  @override
  Future<CacheResponse?> get(String key) => _watch(() => _inner.get(key));

  @override
  Future<List<CacheResponse>> getFromPath(
    RegExp pathPattern, {
    Map<String, String?>? queryParams,
  }) => _watch(() => _inner.getFromPath(pathPattern, queryParams: queryParams));

  @override
  Future<void> set(CacheResponse response) =>
      _watch(() => _inner.set(response));

  @override
  Future<void> delete(String key, {bool staleOnly = false}) =>
      _watch(() => _inner.delete(key, staleOnly: staleOnly));

  @override
  Future<void> deleteFromPath(
    RegExp pathPattern, {
    Map<String, String?>? queryParams,
  }) => _watch(
    () => _inner.deleteFromPath(pathPattern, queryParams: queryParams),
  );

  @override
  Future<void> clean({
    CachePriority priorityOrBelow = CachePriority.high,
    bool staleOnly = false,
  }) => _watch(
    () => _inner.clean(priorityOrBelow: priorityOrBelow, staleOnly: staleOnly),
  );

  @override
  Future<void> close() => _watch(_inner.close);

  @override
  bool pathExists(
    String url,
    RegExp pathPattern, {
    Map<String, String?>? queryParams,
  }) => _inner.pathExists(url, pathPattern, queryParams: queryParams);
}

/// A [_ReportingStore] that keeps the streaming the library uses when the
/// app's store offers it.
class _ReportingStreamingStore extends _ReportingStore
    implements StreamingCacheStore {
  new(StreamingCacheStore super._inner);

  StreamingCacheStore get _streaming => _inner as StreamingCacheStore;

  @override
  Future<StreamingEntry?> getHeaders(String key) =>
      _watch(() => _streaming.getHeaders(key));

  @override
  Future<Stream<List<int>>?> readContent(StreamingEntry entry) =>
      _watch(() => _streaming.readContent(entry));

  @override
  Future<bool> setHeaders(StreamingEntry entry, CacheResponse response) =>
      _watch(() => _streaming.setHeaders(entry, response));

  @override
  Future<CacheContentSink> openWrite(CacheResponse response) =>
      _watch(() => _streaming.openWrite(response));
}

/// Forwards to the real handler. A request the library made conditional
/// accepts `304`, so revalidation stays on the response path, where every
/// interceptor, `ConcurrencyLimitInterceptor` included, sees a response.
class _RevalidatingHandler extends RequestInterceptorHandler {
  new(
    this._handler, {
    required this.hadConditions,
    required this.onHit,
    required this.onNetwork,
  });

  final RequestInterceptorHandler _handler;

  /// Whether the app itself made the request conditional.
  final bool hadConditions;
  final void Function() onHit;

  /// Runs when the request goes on to the network.
  final void Function() onNetwork;

  @override
  void next(RequestOptions requestOptions) {
    onNetwork();
    if (!hadConditions && CacheInterceptor._hasConditions(requestOptions)) {
      final accept = requestOptions.validateStatus;
      requestOptions.validateStatus = (status) =>
          status == 304 || accept(status);
      requestOptions.extra = {...requestOptions.extra, _revalidatingKey: true};
    }
    _handler.next(requestOptions);
  }

  @override
  void resolve(
    Response<dynamic> response, [
    bool callFollowingResponseInterceptor = false,
  ]) {
    onHit();
    _handler.resolve(response, callFollowingResponseInterceptor);
  }

  @override
  void reject(
    DioException error, [
    bool callFollowingErrorInterceptor = false,
  ]) => _handler.reject(error, callFollowingErrorInterceptor);
}

/// Forwards to the real handler.
class _StoringHandler extends ResponseInterceptorHandler {
  new(this._handler, {required this.onPassOn});

  final ResponseInterceptorHandler _handler;

  /// Runs when the library passes the response on.
  final void Function() onPassOn;

  /// A `304` to a request the cache made conditional turns into the stored
  /// response; one still here found no entry, for example after
  /// `clearCache()`, and fails as dio's own `validateStatus` would fail it.
  @override
  void next(Response<dynamic> response) {
    onPassOn();
    if (response.statusCode == 304 &&
        response.requestOptions.extra[_revalidatingKey] == true) {
      _handler.reject(
        DioException.badResponse(
          statusCode: 304,
          requestOptions: response.requestOptions,
          response: response,
        ),
        true,
      );
      return;
    }
    _handler.next(response);
  }

  @override
  void resolve(Response<dynamic> response) => _handler.resolve(response);

  @override
  void reject(
    DioException error, [
    bool callFollowingErrorInterceptor = false,
  ]) => _handler.reject(error, callFollowingErrorInterceptor);
}

/// The offline fallback of [CacheInterceptor.fallback].
class _CacheFallback extends Interceptor {
  new(this._cache);

  final CacheInterceptor _cache;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    // A retry attempt's error passes here inside the retry loop; only the
    // error the loop passes on after its last attempt may fall back.
    if (isOpenRetryAttempt(err.requestOptions)) return handler.next(err);
    final response = await _cache._fallbackFor(err);
    if (response == null) return handler.next(err);
    handler.resolve(response);
  }
}
