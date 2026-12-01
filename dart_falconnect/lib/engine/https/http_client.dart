import 'package:dart_falconnect/src/engine/https/adapter/platform_adapter.dart';
import 'package:dart_falconnect/src/engine/https/interceptors/auth_hosts.dart';
import 'package:dart_falconnect/src/engine/https/interceptors/log_redaction.dart'
    show matchesName;
import 'package:dart_falconnect/src/src.dart';

/// Base class of every HTTP client in FalconX: one [Dio] configured by one
/// [HttpClientConfig].
///
/// The client orders the interceptor chain itself: the request stamp when
/// `requestId`, `headerProvider`, or `auth` is set, the config's own
/// `interceptors`, then log, cache, concurrency limit, rate limit, token
/// refresh, retry, the cache's offline fallback when its box enables it,
/// and the exception handler last. [configure] applies a new
/// configuration to requests that start after it returns; requests already
/// running finish on the configuration they started with. Interceptors
/// whose box is unchanged are kept, with their state.
///
/// The config's `ioAdapter` box, on dart:io, or `webAdapter` box, on the
/// web, replaces [dio]'s adapter while it is set; a null box leaves the
/// adapter alone, and a box that returns to null restores the adapter
/// [dio] had before. [configure] closes an adapter it replaces with
/// `force: false`, so requests already running on it finish, and never
/// closes an adapter it did not build.
///
/// A subclass passes its configuration to the super constructor. An
/// interceptor that needs [dio] is built in the subclass constructor body,
/// which then calls [configure].
abstract class BaseHttpClient implements RequestApiService {
  /// Creates a client on [dio] and applies [config].
  ///
  /// [config] owns the base URL, timeouts, content type, redirects,
  /// `validateStatus`, and its header keys, so values set on [dio] for
  /// those are replaced; every other option stays, and so does the adapter
  /// unless the platform's adapter box is set.
  new({required Dio dio, HttpClientConfig config = const HttpClientConfig()})
    : _dio = dio,
      _defaultValidateStatus = BaseOptions().validateStatus {
    configure(config);
  }

  final Dio _dio;
  final ValidateStatus _defaultValidateStatus;
  final NetworkExceptionHandlerInterceptor _defaultExceptionHandler =
      DefaultNetworkExceptionHandlerInterceptor();

  HttpClientConfig? _config;
  AuthSession? _session;
  RequestStampInterceptor? _stamp;
  TokenRefreshInterceptor? _refresh;
  Interceptor? _log;
  CacheInterceptor? _cache;
  ConcurrencyLimitInterceptor? _concurrency;
  Interceptor? _rateLimit;
  RetryInterceptor? _retry;
  HttpClientAdapter? _builtAdapter;
  HttpClientAdapter? _originalAdapter;

  /// The underlying Dio instance, for Retrofit and advanced use.
  Dio get dio => _dio;

  /// The base URL new requests use.
  String get baseUrl => _dio.options.baseUrl;

  /// The Dio base options.
  BaseOptions get options => _dio.options;

  /// The current interceptor chain. Add interceptors through
  /// [addInterceptors] or the config: [configure] rebuilds this list.
  Interceptors get interceptors => _dio.interceptors;

  /// The configuration new requests use.
  HttpClientConfig get currentConfig => _config!;

  /// Applies [config] to requests that start after this call returns.
  ///
  /// Throws, and keeps the current configuration, when an interceptor
  /// cannot be built from [config], dio rejects one of its options, its
  /// `ioAdapter` box is malformed, or its `auth` box has no host to send
  /// the token to: a `baseUrl` with no host and no `allowedHosts`.
  void configure(HttpClientConfig config) {
    config.auth?.checkHosts(config.baseUrl);
    // A dry run on a scratch Dio: dio checks options in its setters, so a
    // value it rejects throws here, before this client changes.
    config.applyTo(Dio());
    // Checked on every platform, so a web build reports a bad pin too.
    config.ioAdapter?.validate();
    final previous = _config;
    final session = _keepOrBuild(
      previous?.auth,
      config.auth,
      _session,
      (box) => AuthSession(box, logPrint: _diagnostic),
    );
    final stamp = _buildStamp(previous, config, session);
    final refresh = session == null
        ? null
        : identical(session, _session) && _refresh != null
        ? _refresh
        : TokenRefreshInterceptor(session: session, dio: _dio);
    final log = _keepOrBuild(
      _logFor(previous?.log, previous?.auth),
      _logFor(config.log, config.auth),
      _log,
      _buildLog,
    );
    final previousCache = _cacheFor(previous?.cache, previous?.auth);
    final cache = _keepOrBuild(
      previousCache,
      _cacheFor(config.cache, config.auth),
      _cache,
      (box) => CacheInterceptor(
        config: _keepStore(box, previousCache),
        logPrint: _diagnostic,
      ),
    );
    final cacheFallback = cache != null && _hasFallback(cache.config)
        ? cache.fallback
        : null;
    final concurrency = _keepOrBuild(
      previous?.concurrency,
      config.concurrency,
      _concurrency,
      (box) => ConcurrencyLimitInterceptor(config: box, logPrint: _diagnostic),
    );
    final rateLimit =
        _rateLimit != null && previous?.rateLimit == config.rateLimit
        ? _rateLimit
        : _buildRateLimit(config.rateLimit);
    final retry = _keepOrBuild(
      previous?.retry,
      config.retry,
      _retry,
      (box) => RetryInterceptor(config: box, dio: _dio, logPrint: _diagnostic),
    );
    final adapterBox = platformAdapterBox(config);
    final adapterBuilt =
        adapterBox != null &&
        (_builtAdapter == null ||
            _builtAdapter is _DisposedAdapter ||
            previous == null ||
            platformAdapterBox(previous) != adapterBox);
    final adapter = adapterBuilt
        ? buildPlatformAdapter(adapterBox)
        : adapterBox == null
        ? null
        : _builtAdapter;

    _applyOptions(previous, config);
    _dio.interceptors
      ..clear()
      ..addAll([
        ?stamp,
        ...config.interceptors,
        ?log,
        ?cache,
        ?concurrency,
        ?rateLimit,
        ?refresh,
        ?retry,
        ?cacheFallback,
        config.exceptionHandler ?? _defaultExceptionHandler,
      ]);
    _swapAdapter(adapter);
    _config = config;
    _session = session;
    _stamp = stamp;
    _refresh = refresh;
    _log = log;
    _cache = cache;
    _concurrency = concurrency;
    _rateLimit = rateLimit;
    _retry = retry;
    if (adapterBox != null &&
        (adapterBuilt || previous?.concurrency != config.concurrency)) {
      adapterDiagnostics(
        config,
        adapterBuilt: adapterBuilt,
      ).forEach(_diagnostic);
    }
  }

  /// Sets the base URL of the current configuration.
  void setupBaseUrl(String baseUrl) {
    configure(currentConfig.copyWith(baseUrl: baseUrl));
  }

  /// Adds [interceptors] to the custom slot of the current configuration,
  /// so they run first and survive later [configure] calls.
  void addInterceptors(Iterable<Interceptor> interceptors) {
    configure(
      currentConfig.copyWith(
        interceptors: [...currentConfig.interceptors, ...interceptors],
      ),
    );
  }

  /// Disposes the stateful interceptors of the current configuration, and
  /// closes the adapter this client built with `force: false`.
  ///
  /// Afterwards every request the cache cannot answer fails with a
  /// [StateError] inside a [DioException], through whichever adapter [dio]
  /// holds: a request that outlives the client never goes out unpinned. A
  /// later [configure] builds new limiters and a new adapter, or restores the
  /// adapter [dio] had before when its config has no adapter box.
  ///
  /// Needed at the end of a test or a CLI; a Flutter app never calls it.
  void dispose() {
    final rateLimit = _rateLimit;
    if (rateLimit is TokenBucketRateLimitInterceptor) {
      rateLimit.dispose();
    } else if (rateLimit is RetryAfterPauseInterceptor) {
      rateLimit.dispose();
    }
    _concurrency?.dispose();
    _rateLimit = null;
    _concurrency = null;
    _swapAdapter(const _DisposedAdapter());
  }

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, Object?>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
    bool? isUseToken,
    required JsonResponseConverter<T> converter,
    RequestErrorCallback<T>? catchError,
  }) => _request(
    'GET',
    path,
    queryParameters: queryParameters,
    options: options,
    cancelToken: cancelToken,
    onReceiveProgress: onReceiveProgress,
    isUseToken: isUseToken,
    converter: converter,
    catchError: catchError,
  );

  @override
  Future<Response<T>> post<T>(
    String path, {
    BaseRequestBody? data,
    Map<String, Object?>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
    bool? isUseToken,
    required JsonResponseConverter<T> converter,
    RequestErrorCallback<T>? catchError,
  }) => _request(
    'POST',
    path,
    data: data?.toJson(),
    queryParameters: queryParameters,
    options: options,
    cancelToken: cancelToken,
    onSendProgress: onSendProgress,
    onReceiveProgress: onReceiveProgress,
    isUseToken: isUseToken,
    converter: converter,
    catchError: catchError,
  );

  @override
  Future<Response<T>> postFormData<T>(
    String path, {
    FormData? data,
    Map<String, Object?>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
    bool? isUseToken,
    required JsonResponseConverter<T> converter,
    RequestErrorCallback<T>? catchError,
  }) => _request(
    'POST',
    path,
    data: data,
    queryParameters: queryParameters,
    options: options,
    cancelToken: cancelToken,
    onSendProgress: onSendProgress,
    onReceiveProgress: onReceiveProgress,
    isUseToken: isUseToken,
    converter: converter,
    catchError: catchError,
  );

  @override
  Future<Response<T>> patch<T>(
    String path, {
    BaseRequestBody? data,
    Map<String, Object?>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
    bool? isUseToken,
    required JsonResponseConverter<T> converter,
    RequestErrorCallback<T>? catchError,
  }) => _request(
    'PATCH',
    path,
    data: data?.toJson(),
    queryParameters: queryParameters,
    options: options,
    cancelToken: cancelToken,
    onSendProgress: onSendProgress,
    onReceiveProgress: onReceiveProgress,
    isUseToken: isUseToken,
    converter: converter,
    catchError: catchError,
  );

  @override
  Future<Response<T>> put<T>(
    String path, {
    BaseRequestBody? data,
    Map<String, Object?>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
    bool? isUseToken,
    required JsonResponseConverter<T> converter,
    RequestErrorCallback<T>? catchError,
  }) => _request(
    'PUT',
    path,
    data: data?.toJson(),
    queryParameters: queryParameters,
    options: options,
    cancelToken: cancelToken,
    onSendProgress: onSendProgress,
    onReceiveProgress: onReceiveProgress,
    isUseToken: isUseToken,
    converter: converter,
    catchError: catchError,
  );

  @override
  Future<Response<T>> putFormData<T>(
    String path, {
    FormData? data,
    Map<String, Object?>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
    bool? isUseToken,
    required JsonResponseConverter<T> converter,
    RequestErrorCallback<T>? catchError,
  }) => _request(
    'PUT',
    path,
    data: data,
    queryParameters: queryParameters,
    options: options,
    cancelToken: cancelToken,
    onSendProgress: onSendProgress,
    onReceiveProgress: onReceiveProgress,
    isUseToken: isUseToken,
    converter: converter,
    catchError: catchError,
  );

  @override
  Future<Response<T>> delete<T>(
    String path, {
    BaseRequestBody? data,
    Map<String, Object?>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    bool? isUseToken,
    required JsonResponseConverter<T> converter,
    RequestErrorCallback<T>? catchError,
  }) => _request(
    'DELETE',
    path,
    data: data?.toJson(),
    queryParameters: queryParameters,
    options: options,
    cancelToken: cancelToken,
    isUseToken: isUseToken,
    converter: converter,
    catchError: catchError,
  );

  /// The one request path behind every public method.
  Future<Response<T>> _request<T>(
    String method,
    String path, {
    Object? data,
    Map<String, Object?>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
    required bool? isUseToken,
    required JsonResponseConverter<T> converter,
    RequestErrorCallback<T>? catchError,
  }) {
    final requestOptions = (options ?? Options()).copyWith(method: method)
      ..useToken = isUseToken ?? options?.useToken ?? true;
    return _dio
        .request<dynamic>(
          path,
          data: data,
          queryParameters: queryParameters,
          options: requestOptions,
          cancelToken: cancelToken,
          onSendProgress: onSendProgress,
          onReceiveProgress: onReceiveProgress,
        )
        .mapJson(converter)
        .catchWhenError(catchError);
  }

  /// Puts [next] on [dio], or the adapter [dio] had before this client
  /// built one when [next] is null, and closes the adapter this client
  /// built before, letting its running requests finish.
  void _swapAdapter(HttpClientAdapter? next) {
    final built = _builtAdapter;
    if (identical(next, built)) return;
    if (built == null) _originalAdapter = _dio.httpClientAdapter;
    _dio.httpClientAdapter = next ?? _originalAdapter!;
    built?.close();
    _builtAdapter = next;
    if (next == null) _originalAdapter = null;
  }

  /// [box], carrying the current cache's memory store when only settings
  /// that leave the stored entries valid changed since [before].
  CacheConfig _keepStore(CacheConfig box, CacheConfig? before) {
    final current = _cache;
    if (current == null ||
        before == null ||
        box.store != null ||
        before.store != null ||
        box.maxSize != before.maxSize) {
      return box;
    }
    return box.copyWith(store: current.store);
  }

  /// [box] with the token header of [auth] added to `redactHeaders` when
  /// that set redacts `authorization`, so a custom header name is redacted
  /// exactly as `Authorization` is.
  static LogConfig? _logFor(LogConfig? box, AuthConfig? auth) {
    if (box == null) return null;
    final names = _withTokenHeader(box.redactHeaders, auth);
    return identical(names, box.redactHeaders)
        ? box
        : box.copyWith(redactHeaders: names);
  }

  /// [box] with the token header of [auth] added to `keyHeaders` when that
  /// set keys by `authorization`, so a custom header name splits entries
  /// per token exactly as `Authorization` does.
  static CacheConfig? _cacheFor(CacheConfig? box, AuthConfig? auth) {
    if (box == null) return null;
    final names = _withTokenHeader(box.keyHeaders, auth);
    return identical(names, box.keyHeaders)
        ? box
        : box.copyWith(keyHeaders: names);
  }

  /// [names] plus the token header of [auth], lowercased, when [names]
  /// holds `authorization` and not that header; otherwise [names] itself.
  static Set<String> _withTokenHeader(Set<String> names, AuthConfig? auth) {
    final header = auth?.headerName.toLowerCase();
    if (header == null ||
        matchesName(header, names) ||
        !matchesName('authorization', names)) {
      return names;
    }
    return {...names, header};
  }

  static bool _hasFallback(CacheConfig box) =>
      box.hitCacheOnNetworkFailure || box.hitCacheOnErrorCodes.isNotEmpty;

  /// Keeps [current] when its box did not change, else builds a new one.
  static I? _keepOrBuild<B extends Object, I extends Object>(
    B? before,
    B? after,
    I? current,
    I Function(B box) build,
  ) {
    if (after == null) return null;
    if (current != null && before == after) return current;
    return build(after);
  }

  /// The stamp for [next]: none when it stamps nothing, the current one
  /// when its inputs are unchanged, else a new one.
  RequestStampInterceptor? _buildStamp(
    HttpClientConfig? previous,
    HttpClientConfig next,
    AuthSession? session,
  ) {
    if (next.requestId == null &&
        next.headerProvider == null &&
        session == null) {
      return null;
    }
    final current = _stamp;
    if (current != null &&
        previous?.requestId == next.requestId &&
        previous?.headerProvider == next.headerProvider &&
        identical(current.auth, session)) {
      return current;
    }
    return RequestStampInterceptor(
      requestId: next.requestId,
      headerProvider: next.headerProvider,
      auth: session,
      dio: _dio,
    );
  }

  Interceptor _buildLog(LogConfig box) => switch (box) {
    PrettyLogConfig() => _buildPrettyLog(box),
    JsonLogConfig() => HttpJsonLogInterceptor(config: box),
  };

  HttpLogInterceptor _buildPrettyLog(PrettyLogConfig box) {
    final log = HttpLogInterceptor(
      request: box.request,
      requestHeader: box.requestHeader,
      requestBody: box.requestBody,
      responseHeader: box.responseHeader,
      responseBody: box.responseBody,
      maxBodyBytes: box.maxBodyBytes,
      error: box.error,
      redactHeaders: box.redactHeaders,
      redactQueryParameters: box.redactQueryParameters,
    );
    final printer = box.logPrint;
    if (printer != null) log.logPrint = printer;
    return log;
  }

  Interceptor? _buildRateLimit(RateLimitConfig box) => switch (box) {
    NoRateLimitConfig() => null,
    PauseOnlyRateLimitConfig() => RetryAfterPauseInterceptor(
      config: box,
      logPrint: _diagnostic,
    ),
    TokenBucketRateLimitConfig() => TokenBucketRateLimitInterceptor(
      config: box,
      logPrint: _diagnostic,
    ),
  };

  /// Writes the options [next] owns and removes the header keys that
  /// [previous] set and [next] drops. Other fields and keys stay.
  void _applyOptions(HttpClientConfig? previous, HttpClientConfig next) {
    if (previous != null) {
      final kept = next.effectiveHeaders;
      for (final key in previous.effectiveHeaders.keys) {
        if (!kept.containsKey(key)) _dio.options.headers.remove(key);
      }
    }
    next.applyTo(_dio);
    _dio.options.validateStatus = next.validateStatus ?? _defaultValidateStatus;
  }

  /// Prints an interceptor diagnostic through the current log box, as a
  /// JSON line when the box is a [JsonLogConfig]. A printer that throws is
  /// ignored, so a diagnostic never fails a request.
  void _diagnostic(String message) {
    final log = _config?.log;
    if (log == null || !log.diagnostics) return;
    final line = switch (log) {
      PrettyLogConfig() => message,
      JsonLogConfig() => jsonEncode({
        'timestamp': clock.now().toUtc().toIso8601String(),
        'severity_text': 'DEBUG',
        'body': message,
      }),
    };
    try {
      final printer = log.logPrint;
      if (printer != null) {
        printer(line);
      } else {
        // Diagnostics go to the console when the config sets no printer.
        // ignore: avoid_print
        print(line);
      }
    } on Object {
      // A broken log sink must not turn a request into a failure.
    }
  }
}

/// Answers every request with an error, for a client that was disposed.
class _DisposedAdapter implements HttpClientAdapter {
  const new();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => Future.error(
    DioException(
      requestOptions: options,
      type: DioExceptionType.unknown,
      error: StateError('client disposed'),
    ),
  );

  @override
  void close({bool force = false}) {}
}
