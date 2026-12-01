export 'batch_json_rpc_item.dart';
export 'batch_rpc_request.dart';
export 'exceptions/exceptions.dart';
export 'json_rpc_error.dart';
export 'json_rpc_request.dart';
export 'json_rpc_response.dart';
export 'json_rpc_result.dart';

/// Base class for all JSON-RPC 2.0 message types.
///
/// Holds the protocol version string and an optional request identifier.
abstract class JsonRpc {
  /// Creates a [JsonRpc] with an optional request [id].
  const new({this.id});

  /// The JSON-RPC protocol version; null means the sender's own default.
  String? get jsonrpc;

  /// Optional request identifier, an `int` or a `String`.
  final Object? id;
}
