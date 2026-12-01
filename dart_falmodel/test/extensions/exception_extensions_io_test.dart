@TestOn('vm')
library;

import 'dart:io' show IOException, WebSocketException;

import 'package:dart_falmodel/src/src.dart';
import 'package:test/test.dart';

class _OtherIoException implements IOException;

void main() {
  test('WebSocketException maps to ConnectivityErrorType.socket', () {
    final exception = const WebSocketException('closed').toException();

    expect(exception.type, ConnectivityErrorType.socket);
  });

  test('a generic IOException maps to SystemErrorType.unknown', () {
    expect(_OtherIoException().toException().type, SystemErrorType.unknown);
  });
}
