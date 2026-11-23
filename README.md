# dart-falconx

Dart packages for HTTP, WebSocket, and JSON-RPC clients, data models and exceptions, and everyday extensions. They work in Flutter apps and in pure-Dart servers and CLIs.

## Packages

- `dart_falconx`: umbrella package. It re-exports the three packages below, so one import covers them all.
- `dart_falconnect`: HTTP, WebSocket, and JSON-RPC clients.
- `dart_falmodel`: data models, `Result`, and exceptions.
- `dart_faltool`: extensions, helpers, and re-exported third-party packages.

Each package depends only on the packages listed after it, so you can list `dart_falconnect`, `dart_falmodel`, or `dart_faltool` on its own.

## Add a dependency

The packages are not on pub.dev. Add them as git dependencies in `pubspec.yaml`:

```yaml
dependencies:
  dart_falconx:                      # or only dart_falconnect / dart_falmodel / dart_faltool
    git:
      url: https://github.com/Nextzy/dart-falconx
      ref: <version>                 # the release tag you want
      path: dart_falconx             # dart_falconnect / dart_falmodel / dart_faltool
environment:
  sdk: ">=3.13.0 <4.0.0"
```

Use the same `ref` for every falconx package you list, and copy the `url` exactly. Then run:

```sh
dart pub get
```

## Agent skills

Each package ships agent skills that tell a coding agent which falconx package to use and how to call it. They install with the Dart [`skills`](https://pub.dev/packages/skills) CLI. The CLI scans only the packages your `pubspec.yaml` lists directly, so you get the skills of the packages you list.

Run this from your project:

```sh
dart run skills@ get
```

Add `--all` to install every skill without prompting.

If you copied `dart-falconx-package` into `.claude/skills/` (or another skills folder) by hand, delete that copy first, then run `get`.

| Package you list  | Skills you get                                                                                   |
|-------------------|--------------------------------------------------------------------------------------------------|
| `dart_falconx`    | `dart-falconx-package`, `dart-falconx-falconnect-network`, `dart-falconx-falmodel-models`, `dart-falconx-faltool-utils` |
| `dart_falconnect` | `dart-falconnect-network`                                                                        |
| `dart_falmodel`   | `dart-falmodel-models`                                                                           |
| `dart_faltool`    | `dart-faltool-utils`                                                                             |

The `dart_falconx` skills include generated copies of the other three skills, because the CLI does not follow transitive dependencies.
