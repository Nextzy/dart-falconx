---
name: dart-falconx-package
description: Use when a Dart or Flutter project lists dart_falconx in pubspec.yaml, or you are choosing which falconx package to list, adding its git dependency, or importing it, before writing HTTP, WebSocket, JSON-RPC, error-handling, model, utility, or extension code with it.
---

# dart-falconx package

Answers "which falconx package do I list and import?" here and routes "how do I call it?" to the skill that package ships.

## Setup

```yaml
dependencies:
  dart_falconx:                      # or only dart_falconnect / dart_falmodel / dart_faltool
    git:
      url: https://github.com/Nextzy/dart-falconx
      ref: <latest_tag>              # see `git ls-remote --tags`
      path: dart_falconx             # dart_falconnect / dart_falmodel / dart_faltool
environment:
  sdk: ">=3.13.0 <4.0.0"
```

Each package brings the packages it depends on: `dart_falconnect` brings `dart_falmodel` and `dart_faltool`, and `dart_falmodel` brings `dart_faltool`. Listing `dart_falmodel` or `dart_faltool` alone needs 2.3.0 or newer; earlier releases resolve only through `dart_falconx` or `dart_falconnect`.

From 2.3.1 on, list any mix of packages with the same tag, across every pubspec in a workspace. Copy the `url` exactly: each package names its siblings with that spelling, and pub treats a `.git` suffix, an SSH URL, or any other spelling as a different source. Releases 2.3.0 and earlier need one commit hash for every listed package instead of a tag.

To build against a local clone, put `dependency_overrides` with `path:` entries in a gitignored `pubspec_overrides.yaml` beside the app's `pubspec.yaml`, or at the workspace root; pub ignores the file inside a workspace member.

```dart
import 'package:dart_falconx/dart_falconx.dart';        // umbrella: all three packages
import 'package:dart_falconnect/dart_falconnect.dart';  // single-package consumers
import 'package:dart_falmodel/dart_falmodel.dart';
import 'package:dart_faltool/dart_faltool.dart';
```

Retrofit, Freezed, and JsonSerializable codegen runs in the consumer project: `dart run build_runner build --delete-conflicting-outputs`.

## Which package

`dart_falconx` re-exports the barrels of the three packages below and ships a copy of the skill that each of those packages ships. A project that lists a single package gets that package's skill only; read the skill shipped for the package in the table.

| Need                                                                                                                                  | Package           |
|---------------------------------------------------------------------------------------------------------------------------------------|-------------------|
| Typed REST client, converter-based HTTP, auth token refresh, interceptors, caching, rate limiting, certificate pinning                | `dart_falconnect` |
| WebSocket streams, JSON-RPC 2.0 calls, local-first repository (`DatasourceBoundState`)                                                | `dart_falconnect` |
| `Result`, `CommonException`, `NetworkException`, JSON-RPC exceptions                                                                  | `dart_falmodel`   |
| `BaseModel`, request and response bodies, `PaginatedResponse`, `UserFeedback`                                                         | `dart_falmodel`   |
| String, DateTime, num, Object, collection, Future, and Stream extensions; `TypeId`, `UuidGenerator`, `AppInfo`, security helpers      | `dart_faltool`    |
| Re-exported third-party libs: `dio`, `retrofit`, `dio_cache_interceptor`, `web_socket_channel`                                        | `dart_falconnect` |
| Re-exported third-party libs: `rxdart`, `fpdart`, `equatable`, `dartx`, `intl`, `freezed_annotation`, `json_annotation`, and the rest | `dart_faltool`    |

## Do not reinvent

- Before adding a pub dependency or writing a helper, scan the skill shipped for the package that would own it; the third-party table in each skill lists what its package already re-exports.
- When the umbrella import is present, do not also import a library it re-exports; the symbols are already in scope.

## Out of scope

General Dio, Retrofit, or Freezed usage, and package internals.
