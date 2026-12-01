import 'package:dart_falmodel/src/src.dart';
import 'package:test/test.dart';

void main() {
  test('the generic clientError and serverError types report their class', () {
    expect(NetworkErrorType.clientError.isClientError, isTrue);
    expect(NetworkErrorType.serverError.isServerError, isTrue);
    expect(NetworkErrorType.clientError.isServerError, isFalse);
  });

  test('JsonRpcStringResult and JsonRpcBoolResult can be instantiated', () {
    expect(const JsonRpcStringResult('ok').data, 'ok');
    expect(const JsonRpcBoolResult(true).data, isTrue);
  });
}
