# Changelog

## 2.5.1

### Changed

- `dio_cache_interceptor` upgraded to 4.1.0. `CacheInterceptor` still logs `Skipped the cache` when a store fails, and a store that supports streaming keeps streaming. No public API changed.

### Fixed

- The package skills no longer forbid `dart:io` everywhere. Server code and tools may import it; only code that compiles to web must use `universal_io`.

## 2.5.0

### Added

- Each package now ships its own agent skills, and they install with `dart run skills@ get`. See the README. The skills are:
  - `dart_falconnect`: `dart-falconnect-network`.
  - `dart_falmodel`: `dart-falmodel-models`.
  - `dart_faltool`: `dart-faltool-utils`.
  - `dart_falconx`: the router `dart-falconx-package`, plus generated copies of the other three.
- `melos run skills:sync` regenerates the copies under `dart_falconx/skills/`. `melos run check:skills` fails when a copy has drifted, and `melos run check:skills:test` tests the sync tool.

### Changed

- Dependencies upgraded to their latest versions: `hashlib` 2.4.4, `retrofit_generator` 10.3.3, `melos` 8.10.1. No public API changed.

### Removed

- The repo-root `skills/` folder. If you copied `dart-falconx-package` into `.claude/skills/` by hand, delete that copy and run `dart run skills@ get` instead.
