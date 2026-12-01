import 'package:dart_falconnect/dart_falconnect.dart';
import 'package:dart_falmodel/dart_falmodel.dart';
import 'package:test/test.dart';

void main() {
  test('asResultStream applies handleError to a StateError', () async {
    final results = await DatasourceBoundState.asResultStream<int, int>(
      loadFromDbFuture: () => throw StateError('db'),
      callRemoteFuture: () async => 1,
      handleError: (error, _) => CommonException(
        type: SystemErrorType.unknown,
        userMessage: 'rewritten',
        originalException: error,
      ),
    ).toList();

    expect(results, hasLength(1));
    expect(results.single.exception.userMessage, 'rewritten');
  });
}
