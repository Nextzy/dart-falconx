/// Whether the cache sees the cookies a request carries: true everywhere
/// except the browser, which attaches them below Dio.
library;

export 'cache_cookie_visibility_io.dart'
    if (dart.library.js_interop) 'cache_cookie_visibility_web.dart';
