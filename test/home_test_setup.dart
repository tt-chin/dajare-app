import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

/// 含變身鏡的測試共用設定：iPhone 13 mini 尺寸與減少動畫。
///
/// 變身鏡的星星會一直循環，不減少動畫的話 `pumpAndSettle` 等不到結束。
void useHomeTestSetup() {
  setUp(() {
    final dispatcher =
        TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    dispatcher.implicitView!
      ..physicalSize = const Size(375, 812)
      ..devicePixelRatio = 1;
  });
  tearDown(() {
    final dispatcher = TestWidgetsFlutterBinding.instance.platformDispatcher;
    dispatcher.clearAccessibilityFeaturesTestValue();
    dispatcher.implicitView!.reset();
  });
}
