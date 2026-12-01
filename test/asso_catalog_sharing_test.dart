import 'dart:convert';
import 'dart:io';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:asso/app/modules/import/views/import_view.dart';
import 'package:asso/app/core/controllers/app_config_controller.dart';
import 'package:asso/app/core/utils/app_theme_system.dart';
import 'package:asso/app/data/models/wholesale_models.dart';
import 'package:asso/app/modules/import/views/wholesale_product_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _SharingConfig extends AppConfigController {
  final enabled = false.obs;
  @override
  bool get shareLinksEnabled => enabled.value;
}

void main() {
  late Directory storage;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    storage = await Directory.systemTemp.createTemp('asso-sharing-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => storage.path,
        );
    await GetStorage.init();
  });
  tearDown(Get.reset);
  tearDownAll(() => storage.delete(recursive: true));

  test(
    'une ancienne réponse reste lisible et la boutique ASSO conserve son ID réel',
    () {
      expect(
        WholesaleProduct.fromJson({'id': 7, 'name': 'Article'}).shop,
        isNull,
      );
      final product = WholesaleProduct.fromJson({
        'id': 7,
        'name': 'Article',
        'shop': {
          'id': '11',
          'name': 'ASSO Import Douala',
          'location_label': 'Douala, Cameroun',
        },
      });
      expect(product.shop?.id, 11);
      expect(product.shop?.name, 'ASSO Import Douala');
      expect(WholesaleShop.fromJson({'id': 0}), isNull);
    },
  );

  testWidgets(
    'ASSO partage le produit et sa boutique et réagit à l’activation tardive',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final config =
          Get.put<AppConfigController>(_SharingConfig()) as _SharingConfig;
      final shared = <String>[];
      const channel = MethodChannel('dev.fluttercommunity.plus/share');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        shared.add(call.arguments['text'] as String);
        return 'success';
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppThemeSystem.getLightTheme(),
          getPages: [
            GetPage(
              name: '/vendor-details',
              page: () => const Scaffold(body: Text('Boutique ouverte')),
            ),
          ],
          home: const WholesaleProductView(
            product: WholesaleProduct(
              id: 7,
              name: 'Article ASSO',
              currency: 'XAF',
              priceTiers: [],
              shop: WholesaleShop(id: 11, name: 'ASSO Import Douala'),
            ),
            shippingOptions: [],
            countryFlag: '🇨🇳',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.share_rounded), findsNothing);
      config.enabled.value = true;
      await tester.pumpAndSettle();
      final productShare = find.byTooltip('product.share.action'.tr);
      expect(productShare, findsOneWidget);
      await tester.tap(productShare);
      await tester.pumpAndSettle();
      final shopShare = find.byTooltip('vendor_details.share'.tr);
      await tester.ensureVisible(shopShare);
      await tester.tap(shopShare);
      await tester.pumpAndSettle();
      expect(shared, [
        'Article ASSO\nhttps://asso-dashboard.sbs/p/7',
        'ASSO Import Douala\nhttps://asso-dashboard.sbs/b/11',
      ]);
      final shopLink = find.text('ASSO Import Douala');
      await tester.ensureVisible(shopLink);
      await tester.tap(shopLink);
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/vendor-details');
      expect(Get.arguments, {'shop_id': '11'});
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('la tuile ASSO partage sans ouvrir la fiche produit', (
    tester,
  ) async {
    final config =
        Get.put<AppConfigController>(_SharingConfig()) as _SharingConfig;
    String? shared;
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      shared = call.arguments['text'] as String;
      return 'success';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final client = MockClient(
      (request) async => http.Response(
        jsonEncode({
          'success': true,
          if (request.url.path.endsWith('/import-countries'))
            'countries': [
              {'code': 'CN', 'name': 'Chine', 'flag': '🇨🇳'},
            ]
          else ...{
            'country': {'code': 'CN', 'flag': '🇨🇳'},
            'products': [
              {'id': 7, 'name': 'Article ASSO', 'origin_country': 'CN'},
            ],
            'shipping_options': [],
            'pagination': {'has_more': false},
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    await http.runWithClient(() async {
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppThemeSystem.getLightTheme(),
          home: const Scaffold(body: ImportView()),
        ),
      );
      await tester.pumpAndSettle();
      config.enabled.value = true;
      await tester.pumpAndSettle();
      final icon = find.byTooltip('product.share.action'.tr);
      expect(icon, findsOneWidget);
      await tester.tap(icon);
      await tester.pumpAndSettle();
      expect(shared, 'Article ASSO\nhttps://asso-dashboard.sbs/p/7');
      expect(find.byType(WholesaleProductView), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }, () => client);
  });
}
