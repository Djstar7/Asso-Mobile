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

  testWidgets(
    'une icone partage le lien profond de la boutique lorsque le partage est actif',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final config =
          Get.put<AppConfigController>(_SharingConfig()) as _SharingConfig;
      final controller = VendorDetailsController()..shopId = '11';
      controller.isLoading.value = false;
      controller.shopData.value = {
        'id': 11,
        'name': 'ASSO Import Douala',
        'products': [],
      };
      addTearDown(controller.onClose);
      MethodCall? shared;
      const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(shareChannel, (call) async {
        shared = call;
        return 'success';
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(shareChannel, null);
      });
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppThemeSystem.getLightTheme(),
          home: VendorDetailsView(pageController: controller),
        ),
      );
      await tester.pumpAndSettle();
      final shareIcon = find.byIcon(Icons.share_rounded);
      expect(shareIcon, findsOneWidget);
      expect(find.text('vendor_details.share'.tr), findsNothing);
      expect(find.byIcon(Icons.link_rounded), findsNothing);
      await tester.tap(shareIcon);
      await tester.pumpAndSettle();
      expect(
        shared?.arguments['text'],
        'ASSO Import Douala\nhttps://asso-dashboard.sbs/b/11',
      );
      config.enabled.value = false;
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.share_rounded), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
