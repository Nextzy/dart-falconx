import 'package:dart_falconnect/dart_falconnect.dart';
import 'package:test/test.dart';

import '_scripted_adapter.dart';

/// Answers `Vary: Cookie` twice to the same URL and returns the adapter.
Future<ScriptedAdapter> _varyOnCookie() async {
  final adapter = ScriptedAdapter([
    reply(200, headers: {'cache-control': 'max-age=60', 'vary': 'Cookie'}),
  ]);
  final dio = Dio(BaseOptions(baseUrl: 'https://a.test'))
    ..httpClientAdapter = adapter
    ..transformer = FoldingTransformer()
    ..interceptors.add(CacheInterceptor());

  await dio.get<dynamic>('/me');
  await dio.get<dynamic>('/me');
  return adapter;
}

void main() {
  test('on the web, a response that varies on Cookie is not stored', () async {
    expect((await _varyOnCookie()).requests, hasLength(2));
  }, testOn: 'browser');

  test('with dart:io, a response that varies on Cookie is stored', () async {
    expect((await _varyOnCookie()).requests, hasLength(1));
  }, testOn: 'vm');
}
