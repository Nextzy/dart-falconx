@TestOn('vm')
library;

import 'dart:io';

import 'package:dart_faltool/src/utils/app_info_io.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('app_info_io_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  String write(String content) {
    final file = File('${dir.path}/pubspec.yaml')..writeAsStringSync(content);
    return file.path;
  }

  test('loadVersion returns the version string', () {
    expect(loadVersion(write('name: a\nversion: 1.2.3\n')), '1.2.3');
  });

  test('loadVersion returns null for a malformed pubspec', () {
    expect(loadVersion(write('')), isNull);
    expect(loadVersion(write('version: 1\n')), isNull);
    expect(loadVersion(write('- a\n- b\n')), isNull);
  });
}
