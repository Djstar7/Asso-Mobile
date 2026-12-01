import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'package:asso/app/core/values/constants.dart';
import 'package:asso/app/core/utils/share_links.dart';
import 'package:asso/app/modules/product/controllers/product_controller.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => '.',
        );
    await GetStorage.init();
  });

  tearDown(Get.reset);

  group('Lien de partage', () {
    test('un produit se partage sous /p/{id}, une boutique sous /b/{id}', () {
      final url = AppConstants.productUrl(35);

      expect(url, 'https://asso-dashboard.sbs/p/35');
      expect(AppConstants.shopUrl(4), 'https://asso-dashboard.sbs/b/4');
    });

    test(
      'partager une boutique transmet son nom et son lien au partage natif',
      () async {
        const channel = MethodChannel('dev.fluttercommunity.plus/share');
        MethodCall? received;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              received = call;
              return 'success';
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null),
        );
        await ShareLinks.shareShop(id: 11, name: 'ASSO Import Douala');
        expect(received?.method, 'share');
        expect(
          received?.arguments['text'],
          'ASSO Import Douala\nhttps://asso-dashboard.sbs/b/11',
        );
        expect(received?.arguments['subject'], 'ASSO Import Douala');
      },
    );

    test('le lien est construit depuis l\'identifiant du produit', () {
      final c = Get.put(ProductController());

      final url = c.shareUrl({'id': 35, 'name': 'Smart TV'});

      expect(url, endsWith('/p/35'));
      expect(url, startsWith('https://'));
    });

    test('sans identifiant, il n\'y a rien à partager', () {
      final c = Get.put(ProductController());

      // Produit de démonstration ou fiche incomplète : diffuser un lien mort
      // serait pire que ne rien proposer.
      expect(c.shareUrl({'name': 'Sans identifiant'}), isNull);
      expect(c.shareUrl({'id': '', 'name': 'Vide'}), isNull);
    });

    test('le chemin partagé est celui déclaré aux plateformes', () {
      // Les fichiers d'association et l'intent-filter Android déclarent
      // /p/* et /b/* : un changement ici ne doit pas passer inaperçu, sinon
      // le système cesse de remettre le lien à l'application.
      final uri = Uri.parse(AppConstants.productUrl(7));

      expect(uri.pathSegments.first, 'p');
      expect(uri.host, AppConstants.shareDomain);
    });
  });
}
