/// A response body passed `IoAdapterConfig.maxResponseBytes`.
///
/// `BaseHttpClient` delivers it as the `error` of a `DioException` whose
/// type is `badResponse`.
class ResponseTooLargeException implements Exception {
  /// Creates a failure for a body over [limit] bytes.
  const new({required this.limit});

  /// The cap, in bytes, that the body passed.
  final int limit;

  @override
  String toString() => 'ResponseTooLargeException: body passed $limit bytes';
}
