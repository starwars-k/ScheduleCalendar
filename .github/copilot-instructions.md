# Copilot & Agent Contribution Rules

## Zero-Syntax-Error & Minimal-Diff Coding

1. **Target files only:** Inspect and edit only files explicitly specified in the prompt. Do not search unrelated files. Make surgical, localized edits; never rewrite large files such as `main.dart` or `settings_page.dart` from scratch. When editing code, verify matching `{ }`, `[ ]`, and `( )` brackets.

2. **Verify before finishing:**
   - For every edited Dart file, run `cd calendar_frontend && flutter analyze --no-fatal-infos <edited_files>` and confirm there are zero errors.
   - Run only targeted test files directly corresponding to the edited feature (for example, `flutter test test/settings_page_test.dart`). Do not run the full test suite unless requested.
   - For every edited Java file, run `cd calendar_backend && ./mvnw test-compile`. If tests are touched, also run only the targeted test class with `./mvnw test -Dtest=<TargetTest>`.

3. **Strict 1-word chat output & no Git commands:** Never run Git commands. After completing edits and verification, respond with ONLY `Done.` (1 word)—zero prose, zero bullet points, and zero summaries.

4. **Flutter Web and assets:** In Web-specific Dart files (`*_web.dart`), do not use `dart:html`, `dart:js_util`, or `dart:js_interop_unsafe`; use `package:web/web.dart` and `dart:js_interop`. When adding an asset file (for example, `assets/data/*.json`), verify that it exists on disk and is listed in `pubspec.yaml`.
