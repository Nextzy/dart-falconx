import 'package:dart_falmodel/src/src.dart';

/// Exception representing HTTP 506 Variant Also Negotiates responses.
///
/// Raised when the server has an internal configuration error due to
/// circular content negotiation.
class NetworkVariantAlsoNegotiatesException extends NetworkServerException {
  /// Creates a [NetworkVariantAlsoNegotiatesException].
  const new({
    super.statusCode = 506,
    super.type = NetworkErrorType.variantAlsoNegotiates,
    super.userMessage,
    super.developerMessage,
    super.response,
    super.requestOptions,
    super.stackTrace,
    super.errors,
    super.data,
    super.originalException,
  });

  @override
  NetworkVariantAlsoNegotiatesException copyWith({
    Object? type,
    String? userMessage,
    String? developerMessage,
    Map<String, dynamic>? data,
    Object? originalException,
    StackTrace? stackTrace,
    int? statusCode,
    Response<dynamic>? response,
    RequestOptions? requestOptions,
    List<NetworkException>? errors,
  }) => NetworkVariantAlsoNegotiatesException(
    statusCode: statusCode ?? this.statusCode,
    type: type ?? this.type,
    userMessage: userMessage ?? this.userMessage,
    developerMessage: developerMessage ?? this.developerMessage,
    data: data ?? this.data,
    originalException: originalException ?? this.originalException,
    response: response ?? this.response,
    requestOptions: requestOptions ?? this.requestOptions,
    stackTrace: stackTrace ?? this.stackTrace,
    errors: errors ?? this.errors,
  );
}
