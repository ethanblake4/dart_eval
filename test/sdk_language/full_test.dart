/// Runs the entire dart-lang/sdk `tests/language` suite under dart_eval.
/// Tagged `sdk-full` and excluded by `dart_test.yaml`, so plain `dart test`
/// stays fast; run explicitly with:
///
///   dart test -P sdk-full test/sdk_language/full_test.dart
@Tags(['sdk-full'])
library;

import 'dart:io';

import 'package:test/test.dart';

import 'sdk_language.dart';

void main() async {
  final suite = await SdkSuite.load(
    negativeMode: Platform.environment['DART_EVAL_SDK_NEGATIVE'] == '1'
        ? 'expect_compile_error'
        : null,
  );
  registerSdkSuite(
    'sdk_language full',
    suite.allTests(),
    suite,
    isolateTests: true,
  );
}
