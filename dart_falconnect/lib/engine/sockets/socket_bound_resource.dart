import 'package:dart_falconnect/src/src.dart';

/// Transforms a WebSocket stream into a `Result`-typed entity stream with
/// optional local persistence.
///
/// Use [asStream] to wrap a raw socket stream with error handling, optional
/// response mapping, and conditional saving.
class SocketBoundResource<EntityType, ResponseType> {
  new _();

  /// Diagnostic tag used in debug log output.
  static const String TAG = 'SocketBoundResource';

  /// Wraps [createCallStream] in a [Stream] of [Result]<[EntityType]>.
  ///
  /// Processes one frame at a time, in source order; a slow [processResponse]
  /// or [saveCallResult] delays later frames.
  ///
  /// [processResponse] maps each [ResponseType] to [EntityType]; required when
  /// the two types differ. [whenSave] determines whether [saveCallResult] is
  /// called. [error] is invoked on failures before emitting a failure result.
  /// Set [log] to `true` to print debug messages.
  static Stream<Result<EntityType>> asStream<EntityType, ResponseType>({
    bool Function(EntityType? data)? whenSave,
    required Stream<ResponseType> Function() createCallStream,
    FutureOr<EntityType> Function(ResponseType result)? processResponse,
    Future<void> Function(EntityType item)? saveCallResult,
    VoidErrorCallback? error,
    bool log = false,
  }) {
    assert(
      ResponseType == EntityType ||
          (!(ResponseType == EntityType) && processResponse != null),
      'You need to specify the `processResponse` '
      'when the EntityType and ResponseType types '
      'are different',
    );

    Result<EntityType> toFailure(Object exception, StackTrace? stackTrace) {
      try {
        error?.call(exception, stackTrace);
        // Catches all exceptions including non-Exception types
        // from external callback code.
        // ignore: avoid_catches_without_on_clauses
      } catch (callbackException, callbackStackTrace) {
        return Result.failure(
          callbackException.toException(stackTrace: callbackStackTrace),
        );
      }

      if (log) {
        // Intentional debug logging for socket operations.
        // ignore: avoid_print
        print('Operation failed $exception');
      }
      return Result.failure(exception.toException(stackTrace: stackTrace));
    }

    Future<Result<EntityType>> toResult(ResponseType response) async {
      try {
        final EntityType data;
        if (processResponse != null) {
          data = await processResponse(response);
        } else {
          data = response as EntityType;
        }

        if ((whenSave?.call(data) ?? false) && saveCallResult != null) {
          await saveCallResult(data);
          if (log) {
            // Intentional debug logging for socket operations.
            // ignore: avoid_print
            print('Success save result data');
          }
        }
        return Result.success(data);
        // Catches all exceptions including non-Exception types
        // from external callback code.
        // ignore: avoid_catches_without_on_clauses
      } catch (exception, stackTrace) {
        return toFailure(exception, stackTrace);
      }
    }

    return createCallStream()
        .asyncMap(toResult)
        .transform(
          StreamTransformer<
            Result<EntityType>,
            Result<EntityType>
          >.fromHandlers(
            handleError: (exception, stackTrace, sink) =>
                sink.add(toFailure(exception, stackTrace)),
          ),
        );
  }
}
