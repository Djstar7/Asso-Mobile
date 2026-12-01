import 'package:asso/app/core/controllers/app_config_controller.dart';
import 'package:asso/app/core/utils/app_theme_system.dart';
import 'package:asso/app/modules/vendorDetails/controllers/vendor_details_controller.dart';
import 'package:asso/app/modules/vendorDetails/views/vendor_details_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _SharingConfig extends AppConfigController {
  final enabled = true.obs;
  @override
  bool get shareLinksEnabled => enabled.value;
}

void main() {
  tearDown(Get.reset);

  testWidgets('un acheteur peut partager et copier le lien de la boutique', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Get.put<AppConfigController>(_SharingConfig());
    final controller = VendorDetailsController()..shopId = '11';
    controller.isLoading.value = false;
    controller.shopData.value = {
      'id': 11,
      'name': 'ASSO Import Douala',
      'products': [],
    };
    addTearDown(controller.onClose);
    MethodCall? shared;
    String? copied;
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      shared = call;
      return 'success';
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(shareChannel, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppThemeSystem.getLightTheme(),
        home: VendorDetailsView(pageController: controller),
      ),
    );
    await tester.pumpAndSettle();
    final shareButton = find.text('vendor_details.share'.tr);
    await tester.ensureVisible(shareButton);
    await tester.tap(shareButton);
    await tester.pumpAndSettle();
    expect(
      shared?.arguments['text'],
      'ASSO Import Douala\nhttps://asso-dashboard.sbs/b/11',
    );
    final copyButton = find.text('vendor_details.copy_link'.tr);
    await tester.tap(copyButton);
    await tester.pumpAndSettle();
    expect(copied, 'https://asso-dashboard.sbs/b/11');
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
