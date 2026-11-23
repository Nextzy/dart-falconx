@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:skills_sync/skills_sync.dart';
import 'package:test/test.dart';

void main() {
  test('shipMap matches every barrel', () async {
    final known = {
      ...shipMap.keys,
      for (final shipped in shipMap.values) ...shipped,
    };
    final roots = await resolvePackageRoots(
      p.normalize(p.absolute('../..')),
      shipMap.keys,
    );

    for (final package in shipMap.keys) {
      final barrel = File(p.join(roots[package]!, 'lib', '$package.dart'));

      expect(
        barrelReexports(barrel.readAsStringSync(), known),
        shipMap[package]!.toSet(),
        reason: package,
      );
    }
  });

  test('barrelReexports keeps only known package exports', () {
    const source = '''
export 'package:a/a.dart';
export 'package:other/other.dart';
export 'src/local.dart';
// export 'package:b/b.dart';
''';

    expect(barrelReexports(source, {'a', 'b'}), {'a'});
  });
}
