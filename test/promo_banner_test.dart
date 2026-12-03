import 'dart:io';

import 'package:asso/app/data/models/promo_banner.dart';
import 'package:asso/app/data/services/promo_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';

void main() {
  late Directory storage;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    storage = await Directory.systemTemp.createTemp('asso-promo-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => storage.path,
        );
    await GetStorage.init();
  });
  tearDownAll(() => storage.delete(recursive: true));

  group('PromoBanner', () {
    test('lit une pub vidéo avec sa destination', () {
      final banner = PromoBanner.fromJson({
        'id': 7,
        'title': 'Noël',
        'subtitle': '',
        'media_type': 'video',
        'image': 'https://api/poster.jpg',
        'video': {
          'url': 'https://api/v.mp4',
          'poster_url': 'https://api/poster.jpg',
          'aspect_ratio': 1.7778,
        },
        'show_popup': true,
        'target_type': 'immo_listing',
        'target_id': 12,
        'cta_label': 'Voir le bien',
      });

      expect(banner.isVideo, isTrue);
      expect(banner.subtitle, isNull); // texte vide = pas de texte
      expect(banner.showPopup, isTrue);
      expect(banner.hasTarget, isTrue);
      expect(banner.targetId, 12);
      expect(banner.videoAspectRatio, closeTo(1.78, 0.01));
    });

    test('ancienne API : un lien seul devient une destination web', () {
      final banner = PromoBanner.fromJson({
        'id': 1,
        'image': 'https://api/a.jpg',
        'link': 'https://example.com',
      });

      expect(banner.targetType, 'url');
      expect(banner.hasTarget, isTrue);
      expect(banner.isVideo, isFalse);
    });

    test('sans destination, la pub ne se touche pas', () {
      final banner = PromoBanner.fromJson({
        'id': 2,
        'image': 'https://api/a.jpg',
        'target_type': 'product',
      });
      expect(banner.hasTarget, isFalse);
    });

    test('une entrée illisible ou sans visuel est ignorée, pas la liste', () {
      final list = PromoBanner.listFrom([
        {'id': 1, 'image': 'https://api/a.jpg'},
        {'title': 'sans id'},
        {'id': 3},
        'texte',
      ]);
      expect(list.map((b) => b.id), [1]);
    });
  });

  test('la pop-up vue aujourd’hui ne revient pas avant demain', () {
    expect(PromoService.seenToday(5), isFalse);
    PromoService.markPopupSeen(5);
    expect(PromoService.seenToday(5), isTrue);
    expect(PromoService.seenToday(6), isFalse);
  });
}
