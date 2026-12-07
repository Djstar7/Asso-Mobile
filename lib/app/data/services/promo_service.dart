import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/auth_guard.dart';
import '../../core/values/constants.dart';
import '../../modules/home/controllers/home_controller.dart';
import '../../modules/immo/immo_nav.dart';
import '../../routes/app_pages.dart';
import '../models/promo_banner.dart';
import '../providers/api_provider.dart';
import 'deep_link_service.dart';

/// Publicités de l'app : chargement par emplacement, comptage des vues et
/// touchers, ouverture de la destination, pop-up d'ouverture.
class PromoService {
  const PromoService._();

  static final GetStorage _storage = GetStorage();
  static const String _popupSeenKey = 'promo_popup_seen';

  /// Vues déjà comptées pendant cette session : une seule par publicité.
  static final Set<int> _counted = {};

  static Future<List<PromoBanner>> fetch(PromoPlacement placement) async {
    try {
      final response = await ApiProvider.get(
        AppConstants.bannersUrl,
        queryParams: {'placement': placement.api},
      );
      if (!response.success) return const [];
      return PromoBanner.listFrom(response.data?['banners']);
    } catch (e) {
      debugPrint('[Promo] ${placement.api} illisible : $e');
      return const [];
    }
  }

  /// Pop-up à afficher à l'ouverture, ou null (aucune, ou déjà vue aujourd'hui).
  static Future<PromoBanner?> popupToShow() async {
    try {
      final response = await ApiProvider.get(
        AppConstants.bannersUrl,
        queryParams: {'popup': 1},
      );
      if (!response.success) return null;
      final list = PromoBanner.listFrom(response.data?['banners']);
      if (list.isEmpty) return null;
      final banner = list.first;
      return seenToday(banner.id) ? null : banner;
    } catch (e) {
      debugPrint('[Promo] pop-up illisible : $e');
      return null;
    }
  }

  static String _today() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  static bool seenToday(int id) {
    final seen = _storage.read<Map>(_popupSeenKey) ?? const {};
    return seen['$id'] == _today();
  }

  /// Une pop-up ne revient pas avant le lendemain.
  static void markPopupSeen(int id) {
    final today = _today();
    final seen =
        Map<String, dynamic>.from(_storage.read<Map>(_popupSeenKey) ?? const {})
          ..removeWhere(
            (_, day) => day != today,
          ); // les jours passés ne servent plus
    seen['$id'] = today;
    _storage.write(_popupSeenKey, seen);
  }

  static void trackImpression(PromoBanner banner) {
    if (!_counted.add(banner.id)) return;
    _track(banner.id, 'impression');
  }

  static void _track(int id, String event) {
    // Sans réponse attendue : un comptage perdu ne gêne pas l'utilisateur.
    unawaited(
      ApiProvider.post('${AppConstants.bannersUrl}/$id/$event').then(
        (_) {},
        onError: (Object e) =>
            debugPrint('[Promo] comptage $event impossible : $e'),
      ),
    );
  }

  /// Ouvre la destination de la publicité. Sans destination, ne fait rien.
  static Future<void> open(PromoBanner banner) async {
    if (!banner.hasTarget) return;
    _track(banner.id, 'click');

    final id = banner.targetId;
    switch (banner.targetType) {
      case 'product':
        await _deepLink(AppConstants.productUrl(id!));
      case 'shop':
        await _deepLink(AppConstants.shopUrl(id!));
      case 'immo_home':
        _openImmoHome();
      case 'diaspo_home':
        _openDiaspoHome();
      case 'immo_listing':
        _openImmo(ImmoNav.listing, id!);
      case 'immo_cabinet':
        _openImmo(ImmoNav.cabinet, id!);
      case 'url':
        final uri = Uri.tryParse(banner.link!);
        if (uri == null) return;
        // Un lien vers l'app (produit, boutique) s'ouvre dans l'app.
        if (DeepLinkService.isShareLink(uri)) {
          await _deepLink(banner.link!);
        } else {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
    }
  }

  static Future<void> _deepLink(String url) async {
    if (!Get.isRegistered<DeepLinkService>()) return;
    await Get.find<DeepLinkService>().handleExternal(Uri.parse(url));
  }

  /// Ouvre la rubrique Immobilier sur son accueil (déjà ouverte : rien à faire).
  static void _openImmoHome() {
    if (ImmoNav.isMounted) return;
    if (Get.isRegistered<HomeController>()) {
      Get.find<HomeController>().openRealEstate();
    }
  }

  /// Ouvre l'accueil Diaspo, comme le raccourci de l'accueil : un visiteur
  /// non connecté est invité à se connecter. Déjà sur Diaspo : rien à faire.
  static void _openDiaspoHome() {
    if (Get.currentRoute == Routes.DIASPO) return;
    final context = Get.context;
    if (context == null) return;
    AuthGuard.navigateIfAuthenticated(
      context,
      Routes.DIASPO,
      featureName: 'home.feature.diaspora_mode'.tr,
      useDialog: true,
    );
  }

  /// Dans la rubrique déjà ouverte, la fiche s'empile ; sinon la rubrique
  /// s'ouvre directement sur la fiche.
  static void _openImmo(String route, int id) {
    if (ImmoNav.isMounted) {
      ImmoNav.push(route, arguments: id);
      return;
    }
    if (Get.isRegistered<HomeController>()) {
      Get.find<HomeController>().openRealEstate(
        initialRoute: route,
        arguments: id,
      );
    }
  }
}
