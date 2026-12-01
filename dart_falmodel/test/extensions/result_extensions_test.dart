import 'dart:async';

import 'package:dart_falmodel/dart_falmodel.dart';
import 'package:test/test.dart';

void main() {
  group('runCatching', () {
    test('returns a success Result from execute unchanged', () async {
      final result = await runCatching(() async => Result.success(42));

      expect(result.isSuccess, isTrue);
      expect(result.value, 42);
    });

    test('returns a failure Result from execute unchanged', () async {
      const exception = CommonException(type: 'TEST');

      final result = await runCatching<int>(
        () async => Result.failure(exception),
      );

      expect(result.isFailure, isTrue);
      expect(result.exception, same(exception));
    });

    test('wraps a thrown CommonException as is', () async {
      const exception = CommonException(type: 'TEST');

      final result = await runCatching<int>(() async => throw exception);

      expect(result.isFailure, isTrue);
      expect(result.exception, same(exception));
    });

    test('converts any other throw through toException()', () async {
      final result = await runCatching<int>(
        () async => throw const FormatException('bad input'),
      );

      expect(result.isFailure, isTrue);
      expect(result.exception.type, InputErrorType.invalidFormat);
    });
  });

  test('runCatching keeps the stack trace of the throw site', () async {
    final thrownAt = StackTrace.current;

    final result = await runCatching<int>(
      () async =>
          Error.throwWithStackTrace(const FormatException('x'), thrownAt),
    );

    // dart2js re-wraps a caught StackTrace, so compare the text, not identity.
    expect(result.exception.stackTrace.toString(), thrownAt.toString());
  });

  group('Stream.toResult', () {
    test('emits a failure for a stream error and keeps going', () async {
      final source = Stream<int>.multi((controller) {
        controller
          ..add(1)
          ..addError(const FormatException('boom'))
          ..add(2);
        unawaited(controller.close());
      });

      final events = await source.toResult().toList();

      expect(events.map((event) => event.isSuccess), [true, false, true]);
      expect(events[1].exception.originalException, isA<FormatException>());
    });
  });

  group('Stream<Result>.mapResult', () {
    test('emits a failure for a source stream error and keeps going', () async {
      final source = Stream<Result<int>>.multi((controller) {
        controller
          ..add(Result.success(1))
          ..addError(const FormatException('boom'))
          ..add(Result.success(2));
        unawaited(controller.close());
      });

      final events = await source.mapResult<int>((value) => value).toList();

      expect(events.map((event) => event.isSuccess), [true, false, true]);
      expect(events[1].exception.originalException, isA<FormatException>());
    });

    test('emits a failure when the transform throws', () async {
      final events = await Stream.value(Result.success(1))
          .mapResult<int>((_) => throw const FormatException('x'))
          .toList();

      expect(events.single.isFailure, isTrue);
      expect(events.single.exception.originalException, isA<FormatException>());
    });
  });

  group('Stream<Result>.partition', () {
    test('cancels the source once both outputs are cancelled', () async {
      var cancelled = false;
      final controller = StreamController<Result<int>>.broadcast(
        onCancel: () => cancelled = true,
      );
      final (successes, failures) = controller.stream.partition();

      final first = successes.listen((_) {});
      final second = failures.listen((_) {});
      await first.cancel();
      expect(cancelled, isFalse);
      await second.cancel();

      expect(cancelled, isTrue);
      await controller.close();
    });
  });
}
