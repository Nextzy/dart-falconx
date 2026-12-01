import 'package:dart_falmodel/src/src.dart';
import 'package:test/test.dart';

void main() {
  group('Result transforms that throw', () {
    test('map captures the thrown error in a failure', () {
      final result = Result.success(1)
          .map<int>((_) => throw const FormatException('x'));

      expect(result.isFailure, isTrue);
      expect(result.exception.originalException, isA<FormatException>());
    });

    test('flatMap captures the thrown error in a failure', () {
      final result = Result.success(1)
          .flatMap<int>((_) => throw const FormatException('x'));

      expect(result.isFailure, isTrue);
      expect(result.exception.originalException, isA<FormatException>());
    });

    test('recover wraps the fallback error, not the original failure', () {
      const original = CommonException(type: SystemErrorType.unknown);

      final result = Result<int>.failure(original)
          .recover((_) => throw const FormatException('fallback broke'));

      expect(result.exception, isNot(same(original)));
      expect(result.exception.originalException, isA<FormatException>());
    });

    test('recoverWith wraps the fallback error, not the original failure', () {
      const original = CommonException(type: SystemErrorType.unknown);

      final result = Result<int>.failure(original)
          .recoverWith((_) => throw const FormatException('fallback broke'));

      expect(result.exception, isNot(same(original)));
      expect(result.exception.originalException, isA<FormatException>());
    });
  });

  test('valueOr returns a null success value, not the default', () {
    expect(Result<int?>.success(null).valueOr(5), isNull);
  });

  test('updateFailMessage keeps the NetworkException type and status', () {
    final result = Result<int>.failure(const NetworkNotFoundException())
        .updateFailMessage(userMessage: 'gone');

    expect(result.exception, isA<NetworkNotFoundException>());
    expect((result.exception as NetworkException).statusCode, 404);
    expect(result.exception.userMessage, 'gone');
  });
}
