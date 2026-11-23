/// Packages whose skills each package ships, keyed by the shipping package.
///
/// Mirrors each package's barrel re-exports; a test fails when they drift.
const Map<String, List<String>> shipMap = {
  'dart_falconx': ['dart_falconnect', 'dart_falmodel', 'dart_faltool'],
  'dart_falconnect': [],
  'dart_falmodel': [],
  'dart_faltool': [],
};

final _packageExport = RegExp(
  r'''^\s*export\s+['"]package:([a-z0-9_]+)/''',
  multiLine: true,
);

/// Returns the [known] packages that [barrelSource] re-exports.
Set<String> barrelReexports(String barrelSource, Set<String> known) => {
  for (final match in _packageExport.allMatches(barrelSource))
    if (known.contains(match.group(1))) match.group(1)!,
};
