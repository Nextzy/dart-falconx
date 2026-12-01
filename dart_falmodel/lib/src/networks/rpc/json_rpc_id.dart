/// Returns [value] when it is a JSON-RPC id: an `int`, a `String`, or null.
///
/// Throws [ArgumentError] for any other type.
Object? jsonRpcIdFromJson(Object? value) => switch (value) {
  null || int() || String() => value,
  _ => throw ArgumentError.value(
    value,
    'id',
    'must be an int, a String, or null',
  ),
};
