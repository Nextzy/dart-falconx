# Changelog

## 3.0.1

### Breaking

- `dart_faltool` re-exports `hashlib` 4.2.4 (was 2.4.4), whose API changed: `pbkdf2`, `.pbkdf2`, and `scrypt` require their work factor, `HashRegistry` and `BlockHashRegistry` are gone, and most algorithm classes are `final`. Every `encoding` parameter takes a `Charset`, so pass `Codecs.latin1` where you passed `latin1`. hashlib's changelog from 3.0.0 to 4.2.4 lists the rest.
- `String.hashSha256()` hashes the string as UTF-8. ASCII input gives the same hash as before; non-ASCII input gives a new one. To check a hash stored by 3.0.0 or earlier, compare it with `sha256.convert(s.codeUnits).hex()`.
- Every package requires Dart 3.14.0 or newer.

### Changed

- Dependencies upgraded: `hashlib` 4.2.4, `http_parser` 4.1.3, `test` 1.34.0, `build_runner` 2.17.2, `retrofit_generator` 10.3.4, `very_good_analysis` 11.1.0, `melos` 8.11.1.
- `dart_faltool` also exports hashlib's `Charset` and `Codecs`.
- A `Retry-After` date in RFC 850 form reads its two-digit year by the RFC 9110 50-year rule, from `http_parser` 4.1.3. Every such year used to read as 19xx.

## 3.0.0

### Breaking

- `CacheInterceptor` no longer stores a response that carries `Set-Cookie` or `Set-Cookie2`, or whose `Vary` names a header outside the cache key. To cache such a response, drop the cookie or add the varied header to `keyHeaders`.
- The default `keyHeaders` now include `cookie`, and entries are keyed per cookie. A request with `noCache` never falls back to a stored entry. After upgrading a persistent store from 2.x, call `clearCache()` once, and on the web call it on logout for every store.
- `BaseHttpClient.configure` throws `ArgumentError` when `auth` is set, `allowedHosts` is null, and `baseUrl` has no host. Set a `baseUrl` with a host, or set `allowedHosts`. It also throws for `allowedHosts: {}` and for an entry with a scheme, port, or path; list bare host names.
- A request to a host other than the base host carries no token, never refreshes, and never calls `onAuthFailed`; an inherited `Authorization` header is removed. List the host in `AuthConfig.allowedHosts` to keep the token. No token goes over plain `http` unless the base URL is `http`. `AuthConfig.==` now compares `allowedHosts` by value.
- `isUseToken` is `bool?` with no default on `RequestApiService` and `BaseHttpClient`. An implementer must change its signature. `null` now follows `Options.useToken`, and an explicit `Options()..useToken = false` is no longer overwritten.
- The pretty log cuts bodies at 4096 bytes and prints `[truncated]`. Set `LogConfig(maxBodyBytes: n)` to change the limit. The default redaction sets list more names; pass your own sets to narrow them. The pretty log prints form field names with `REDACTED` instead of values.
- `LogConfig.when`, `maybeWhen`, and `whenOrNull` pass a positional `int maxBodyBytes` in the pretty variant's callback. Add the parameter to each call.
- A request after `BaseHttpClient.dispose()` fails with a `DioException` that wraps a `StateError`. Before, it went out on the original adapter, unpinned.
- `map`, `flatMap`, `recover`, and `recoverWith` on `Result` return a failure that wraps the error a callback throws. Before, they threw `StateError` or kept the old failure.
- `Stream.toResult` and `Stream.mapResult` emit a failure event for a stream error. Before, the error was dropped.
- `DioException.toException` puts a `String` body into `developerMessage`, not `userMessage`, and a non-`String` `message` no longer throws; it goes to `developerMessage`. A `userMessage` or `developerMessage` the caller passes still wins. `copyWith` takes `originalException` as `Object?`, and `toException` keeps `Error` objects in it.
- A generic `IOException` maps to `SystemErrorType.unknown` (was `storage`). A `WebSocketException` maps to `ConnectivityErrorType.socket`.
- `updateFailMessage` and `copyWith` on a `NetworkException` keep the concrete type. `NetworkException` and its subclasses take `data` and `originalException`.
- `Stream.partition` cancels its source when both outputs have no listener.
- `id` on `JsonRpcRequest`, `JsonRpcResponse`, `JsonRpcErrorResponse`, `.single`, and `BatchJsonRpcBody` is `Object?`, and so is `request(id:)`. Before, it was `int`. Read the id as `Object?` and cast where you need an `int`. `fromJson` throws for an id that is not an `int`, a `String`, or `null`.
- `JsonRpc.jsonrpc` is `String?`. `BatchJsonRpcBody.jsonrpc` has no `'2.0'` default, and a batch item without it sends the service's value. `JsonRpc` no longer takes `jsonrpc` in its constructor.
- `JsonRpcError.data` is `Object?`, and the value `fromJson` stores is unmodifiable. Before, it was `Map<String, dynamic>?`. Read it with a cast, or wrap a non-map as `{'value': data}`. `JsonRpcError.fromJson` no longer rejects a missing or unknown category or an `int` code.
- `batch` throws `ArgumentError`, and sends nothing, for a null or duplicate id or a null method. It no longer drops answers without an id and returns one item per request, in the order sent. `request` throws `StateError` when the response id differs from the request id, compared as text.
- `SocketClient` is a connection state machine. `createChannel`, `closeChannel`, `isClose`, and `setIsClose` are removed; use `connect`, `close`, and `state`. `RequestSocketService` is now `connect`, `request`, `close`, and the streams.
- `SocketClient.close()` is final. A later `request`, `connect`, or `checkConnection` throws `StateError`. Queued requests fail with `StateError`, and the response, binary, and state streams complete. At most 1000 callers may wait on `request()` or `connect()`; the next throws `StateError`.
- `SocketClientException.exception` is `Object?` (was `Exception?`). A scheme other than `ws` or `wss`, a URL with an empty host, or a non-positive `connectTimeout` fails at once with `SocketClientException(exception: ArgumentError)`.
- `SocketOptions` gains `connectTimeout` (default 30 s) and `copyWith(clearData: true)`. Use `clearData: true` where you passed `data: null` to clear `data`.
- Every connect resends the last request body, or the `options.data` set in `setupConfig` when nothing waits.
- An interceptor that throws no longer propagates into the client; the error reaches the zone's uncaught handler.
- `SocketLogInterceptor` no longer writes `ansiColorDisabled`. It prints the URL and frames redacted, prints only the length of a non-JSON frame, and splits error output into Message, Exception, and StackTrace lines.
- `SocketBoundResource.asStream` handles one frame at a time. A slow `processResponse` delays later frames instead of letting them overtake it.
- Removed `Future.retryWithBackoff` (use `retry(() => call())`), `Future.guard` (use an `if` before the call), the `Future.delayed` extension (use `Future.delayed(d, () => call())`), and `Stream.combineLatest` (use `Rx.combineLatest2(a, b, combiner)`).
- `Future.mapError` takes a callback with `(error, stackTrace)` and keeps the original stack trace. `Stream.indexed` counts per listener.
- `addMonths`, `addYears`, and the `subtract*` forms return UTC for a UTC receiver. `addYears` on Feb 29 gives Feb 28, not Mar 1. `addDays`, `subtractDays`, `nextWeekday`, and `previousWeekday` step calendar days and keep the wall-clock time across DST. `weekOfYear` is the true ISO week, so Jan 1 on Friday to Sunday gives 52 or 53. `toUnixTimestamp` and `dateTimeToUnix` floor before 1970 (`-1`, was `0`). `Duration.toHumanReadable` and `toTimeString` print `-` before the text of the absolute value.
- `FalconDynamicTypeCastExtension` is `on Object?`, so a `dynamic` receiver needs `as Object?`. `asInt`, `asIntOr`, and `asIntOrNull` give `FormatException`, the default, or `null` for NaN, Infinity, `|x| >= 2^63`, and an oversized `BigInt`. `asMap`, `asMapOr`, and `asMapOrNull` do the same for a non-`String` key.
- `double.roundToPlaces` returns a non-finite value unchanged. `num?.toIntOrZero()` returns 0 for NaN and Infinity.
- `List.removeNulls()` keeps `''` and does not rewrite nested collections. `removeNullsFromList` is generic: `List<E> removeNullsFromList<E>(List<E>)`. `removeNullOrEmptyString` keeps a nested typed map unchanged instead of throwing.
- Removed `Enum.isEqual` from `FalconEnumExtension`; call the nullable extension, which has the same syntax.
- `unescapeHtml` decodes once, so `&amp;lt;` becomes `&lt;`. `toSnakeCase` and `toKebabCase` trim leading and trailing separators. `truncate` with a length of 0 or less returns `''`.
- `toCamelCase` drops empty words, so `'_hello_world'` gives `'helloWorld'` (was `'HelloWorld'`). `toSnakeCase` and `toKebabCase` collapse repeated separators, so `'hello_World'.toSnakeCase()` gives `hello_world` (was `hello__world`). Check any stored or compared output of these methods.
- `Result.valueOr` returns a `null` success value instead of the default. Use `valueOr(x) ?? x` where you relied on the default for `Result<T?>.success(null)`.
- `PaginatedResponse.isLastPage` is `page >= totalPages`, so `page: 1, totalPages: 0` is now true. A paging loop that relied on false for an empty set now stops.
- `NetworkErrorType.clientError.isClientError` and `serverError.isServerError` are true. Before, they were false. Check any branch that tested these on the two umbrella values.
- `NetworkTimeoutException.timeout` carries `receiveTimeout` on a receive timeout. Before, it carried `connectTimeout`.
- `errorLogger` on `JsonRpcService` also receives transport errors from `request`, `notify`, and `batch`, and each decode anomaly in a batch. An app that alerts on every call sees more of them.

### Security

- `CacheInterceptor` could serve one user's cookie-bound response to another. It now keys on cookies and skips responses that set one, and a `noCache` request no longer reads a stored copy.
- A request to a foreign host could carry the access token, trigger a refresh, or send `Authorization` over plain `http`. The token now goes only to the base host and `allowedHosts`.
- The HTTP log could print secrets and unbounded bodies. It now redacts more names and form values, and cuts bodies at `maxBodyBytes`. A request after `dispose()` can no longer leave on an unpinned adapter.
- The socket client logged the full URL and frames, waited on a handshake with no limit, and queued waiters without a bound. It now redacts, times out the handshake, and caps the queue.
- `IoAdapterConfig.maxResponseBytes` caps the decompressed response body on `dart:io`. An oversized body throws `DioException` with `ResponseTooLargeException`, and a 4xx or 5xx response keeps that error. The default is unlimited.

### Fixed

- A timed-out socket handshake no longer leaks a connection per retry, and its timer is released on every exit.
- `truncate` never splits a surrogate pair.
- `Map.deepMerge(null)` returns a new map, as its doc says. Before, it returned the receiver, so a later change to the result changed the original.
- `TypeId` rejects a code unit above 255 with `FormatException`. Before, it threw `RangeError`.
- An `Error` thrown in a datasource load or a socket processing step becomes `Result.failure`. Before, it escaped as a stream error or an uncaught error.
- Doc examples for `maskEmail`, `maskPhoneNumber`, and `toFormattedString` show the real output.
- The `dart-faltool-utils` skill names the methods the code has: `toBytes`, `countOccurrences`, `capitalizeWords`, `addDays`, `subtractMonths`, `roundToPlaces`, `times`, `removeDuplicates`, `toValueStrings`, and `ignoreErrors`. `third-party.md` lists the hidden `IterableFilter`.

## 2.5.1

### Changed

- `dio_cache_interceptor` upgraded to 4.1.0. `CacheInterceptor` still logs `Skipped the cache` when a store fails, and a store that supports streaming keeps streaming. No public API changed.

### Fixed

- The package skills no longer forbid `dart:io` everywhere. Server code and tools may import it; only code that compiles to web must use `universal_io`.

## 2.5.0

### Added

- Each package now ships its own agent skills, and they install with `dart run skills@ get`. See the README. The skills are:
  - `dart_falconnect`: `dart-falconnect-network`.
  - `dart_falmodel`: `dart-falmodel-models`.
  - `dart_faltool`: `dart-faltool-utils`.
  - `dart_falconx`: the router `dart-falconx-package`, plus generated copies of the other three.
- `melos run skills:sync` regenerates the copies under `dart_falconx/skills/`. `melos run check:skills` fails when a copy has drifted, and `melos run check:skills:test` tests the sync tool.

### Changed

- Dependencies upgraded to their latest versions: `hashlib` 2.4.4, `retrofit_generator` 10.3.3, `melos` 8.10.1. No public API changed.

### Removed

- The repo-root `skills/` folder. If you copied `dart-falconx-package` into `.claude/skills/` by hand, delete that copy and run `dart run skills@ get` instead.
