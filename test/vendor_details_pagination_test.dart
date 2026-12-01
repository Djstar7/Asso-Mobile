import 'dart:async';

import 'package:asso/app/data/providers/api_provider.dart';
import 'package:asso/app/modules/vendorDetails/controllers/vendor_details_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:asso/app/core/utils/app_theme_system.dart';
import 'package:asso/app/modules/vendorDetails/views/vendor_details_view.dart';

ApiResponse pageResult(int page, List<int> ids, {bool more = false}) =>
    ApiResponse(
      success: true,
      message: '',
      statusCode: 200,
      data: {
        'shop': {
          'id': 11,
          'products': [
            for (final id in ids) {'id': id, 'name': 'Article $id'},
          ],
        },
        'stats': {'products_count': 50},
        'pagination': {'current_page': page, 'has_more': more},
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'une page échouée garde les produits et peut être retentée sans doublons',
    () async {
      final requestedPages = <int>[];
      var failNext = true;
      final controller = VendorDetailsController(
        loadShop:
            (
              id, {
              required int page,
              required String search,
              required String sort,
              required bool inStockOnly,
            }) async {
              requestedPages.add(page);
              if (page == 1) return pageResult(1, [1, 2], more: true);
              if (failNext) {
                failNext = false;
                return ApiResponse(
                  success: false,
                  message: 'Connexion perdue',
                  statusCode: 0,
                );
              }
              return pageResult(2, [2, 3]);
            },
      )..shopId = '11';
      addTearDown(controller.onClose);
      await controller.fetchShopDetails();
      await controller.loadMoreProducts();
      expect(controller.products.map((p) => p['id']), [1, 2]);
      expect(controller.hasError.value, false);
      expect(controller.loadMoreError.value, 'Connexion perdue');
      await controller.loadMoreProducts();
      expect(controller.products.map((p) => p['id']), [1, 2, 3]);
      expect(requestedPages, [1, 2, 2]);
      expect(controller.hasMoreProducts.value, false);
      expect(controller.loadMoreError.value, isEmpty);
    },
  );

  test(
    'une ancienne page ne remplace pas les résultats après changement de filtre',
    () async {
      final oldPage = Completer<ApiResponse>();
      final controller = VendorDetailsController(
        loadShop:
            (
              id, {
              required int page,
              required String search,
              required String sort,
              required bool inStockOnly,
            }) async {
              if (page == 2) return oldPage.future;
              return search.isEmpty
                  ? pageResult(1, [1], more: true)
                  : pageResult(1, [42]);
            },
      )..shopId = '11';
      addTearDown(controller.onClose);
      await controller.fetchShopDetails();
      final pending = controller.loadMoreProducts();
      controller.query.value = 'rare';
      await controller.fetchShopDetails();
      oldPage.complete(pageResult(2, [2]));
      await pending;
      expect(controller.visibleProducts.map((p) => p['id']), [42]);
      expect(controller.isLoadingMore.value, false);
      expect(controller.hasMoreProducts.value, false);
    },
  );

  testWidgets('la boutique mobile permet de charger la suite du catalogue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = VendorDetailsController(
      loadShop:
          (
            id, {
            required int page,
            required String search,
            required String sort,
            required bool inStockOnly,
          }) async =>
              page == 1 ? pageResult(1, [1], more: true) : pageResult(2, [2]),
    )..shopId = '11';
    addTearDown(controller.onClose);
    await controller.fetchShopDetails();
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppThemeSystem.getLightTheme(),
        home: VendorDetailsView(pageController: controller),
      ),
    );
    await tester.pumpAndSettle();
    final more = find.text('vendor_details.pagination.load_more'.tr);
    await tester.scrollUntilVisible(
      more,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(controller.products.map((p) => p['id']), [1, 2]);
    expect(more, findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
