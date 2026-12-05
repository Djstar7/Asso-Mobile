import 'package:asso/app/core/utils/app_feedback.dart';
import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/utils/auth_guard.dart';
import '../../../core/utils/app_theme_system.dart';
import '../../myOrder/controllers/my_order_controller.dart';
import '../../../data/models/diaspo_offer.dart';
import '../../../data/providers/diaspo_service.dart';
import '../../tracking/controllers/tracking_controller.dart';
import '../../search/controllers/search_controller.dart' as search_ctrl;
import '../../../data/providers/product_service.dart';
import '../../../data/providers/api_provider.dart';
import '../../../data/providers/auth_service.dart';
import '../../../data/providers/storage_service.dart';
import '../../../data/services/firebase_messaging_service.dart';
import '../../../core/widgets/promo_widgets.dart';
import '../../../data/models/promo_banner.dart';
import '../../../data/services/deep_link_service.dart';
import '../../../data/services/promo_service.dart';
import '../../../routes/app_pages.dart';
import '../../../core/base/safe_controller_mixin.dart';

class HomeController extends GetxController
    with GetSingleTickerProviderStateMixin, SafeControllerMixin {
  // Supprimé scaffoldKey pour éviter les problèmes de GlobalKey duplicate
  // On utilisera Scaffold.of(context) dans la vue à la place

  late TabController tabController;
  final RxInt currentTabIndex = 0.obs;

  /// Rubrique Immobilier ouverte par-dessus les onglets (tuile de l'accueil),
  /// avec la barre du bas toujours visible.
  final RxBool realEstateOpen = false.obs;

  /// Page à ouvrir dans la rubrique (lien profond, notification).
  String? realEstateInitialRoute;
  Object? realEstateInitialArguments;

  /// Défilement du fil d'accueil : la page suivante part quand il reste
  /// environ deux écrans à parcourir, pour que le fil ne s'arrête jamais.
  final ScrollController feedScrollController = ScrollController();

  // Flag pour éviter d'utiliser des ressources disposées
  bool _isDisposed = false;

  /// Getter pour vérifier si le controller est sûr à utiliser
  bool get isSafe => !_isDisposed && isClosed == false;

  /// Destinations de la navigation basse.
  ///
  /// La messagerie et « Ma voix » n'y figurent plus : la première se consulte
  /// depuis la barre du haut, la seconde depuis le menu latéral. Cela laisse
  /// cinq onglets — au-delà, les libellés deviennent illisibles sur un
  /// téléphone étroit.
  List<String> get tabNames => [
    'home.nav.home'.tr,
    'home.nav.search'.tr,
    'home.nav.wholesale'.tr,
    'home.nav.tracking'.tr,
    'home.nav.account'.tr,
  ];

  // Banner
  final PageController bannerController = PageController();
  // Visuels de bienvenue figés tant que la souris est dessus ou le doigt appuyé.
  bool bannerHovered = false;
  int bannerPointersDown = 0;
  final RxInt currentBannerIndex = 0.obs;
  final RxList<Map<String, dynamic>> banners = <Map<String, dynamic>>[].obs;

  // Publicités gérées depuis l'admin (affiche ou vidéo).
  final RxList<PromoBanner> promoCarousel = <PromoBanner>[].obs;
  final RxList<PromoBanner> promoFeed = <PromoBanner>[].obs;
  bool _promoPopupChecked = false;

  // Categories
  final RxList<Map<String, dynamic>> apiCategories =
      <Map<String, dynamic>>[].obs;
  final RxString selectedCategory = 'Tous'.obs;
  final RxInt selectedCategoryId = 0.obs;
  final List<String> categories = ['Tous'];
  final RxList<String> userPreferredCategorySlugs = <String>[].obs;
  final RxMap<String, int> categorySlugToIdMap = <String, int>{}.obs;

  // Products
  final RxList<Map<String, dynamic>> products = <Map<String, dynamic>>[].obs;

  /// Asso Ads — annonces à mettre en avant en haut de l'accueil.
  ///
  /// Extraites du feed plutôt que chargées à part : le serveur décide déjà
  /// quelles campagnes servir et décompte leur quota à ce moment-là. Un appel
  /// séparé facturerait une seconde impression pour un seul affichage.
  final RxList<Map<String, dynamic>> sponsoredProducts =
      <Map<String, dynamic>>[].obs;

  /// Rangée « Petits prix » glissée dans le fil pour casser la grille : les
  /// moins chers de la catégorie affichée (le fil, lui, va du plus récent au
  /// plus ancien, une rangée « Nouveautés » ne ferait que le répéter).
  final RxList<Map<String, dynamic>> lowPriceProducts =
      <Map<String, dynamic>>[].obs;
  final RxBool isLoadingProducts = false.obs;
  final RxBool isLoadingMore = false.obs;
  final RxBool hasMoreProducts = true.obs;

  /// La page suivante n'a pas pu être chargée : le fil propose « Réessayer »
  /// au lieu de relancer l'appel à chaque mouvement du doigt.
  final RxBool loadMoreFailed = false.obs;
  int _currentPage = 1;

  /// Incrémenté à chaque rechargement du fil (catégorie, rafraîchissement) :
  /// une page demandée avant ne doit pas s'ajouter au nouveau fil.
  int _feedGeneration = 0;

  // Passcolis (offres Diaspo) : la bannière annonce le nombre de trajets
  // encore ouverts, et le raccourci Diaspo le porte en pastille.
  final RxList<DiaspoOffer> passcolisOffers = <DiaspoOffer>[].obs;
  final RxBool isLoadingPasscolis = false.obs;

  /// Nombre de favoris, affiché en pastille sur le raccourci et l'icône.
  final RxInt favoritesCount = 0.obs;

  /// Trajets encore réservables : c'est ce que compte la pastille « Diaspo ».
  int get openPasscolisCount =>
      passcolisOffers.where((o) => o.remainingKg > 0).length;

  // Global initial loading flag
  final RxBool isInitialLoading = true.obs;

  // User
  final RxString userName = ''.obs;
  final RxString userAvatar = ''.obs;

  // Fallback banner images (local assets)
  final List<String> fallbackBanners = [
    'assets/images/bann1.webp',
    'assets/images/bann2.webp',
    'assets/images/bann3.webp',
  ];

  @override
  void onInit() {
    print('');
    print('========================================');
    print('🏠 HOME CONTROLLER: onInit() START');
    print('========================================');
    print('  └─ Controller hashCode: ${hashCode}');

    super.onInit();

    // Check for initialTab argument
    final arguments = Get.arguments;
    int initialTab = 0;
    if (arguments != null &&
        arguments is Map &&
        arguments.containsKey('initialTab')) {
      final tabIndex = arguments['initialTab'];
      if (tabIndex is int && tabIndex >= 0 && tabIndex < tabNames.length) {
        initialTab = tabIndex;
        print('  └─ Initial tab set to: $initialTab');
      }
    }

    print('  └─ Creating TabController...');
    tabController = TabController(
      length: tabNames.length,
      vsync: this,
      initialIndex: initialTab,
    );
    tabController.addListener(_onTabChanged);
    currentTabIndex.value = initialTab;
    print('  └─ TabController created: ${tabController.hashCode}');

    // Load user info
    final user = ApiProvider.cachedUser;
    if (user != null) {
      userName.value = '${user['first_name'] ?? ''} ${user['last_name'] ?? ''}'
          .trim();
      userAvatar.value = user['avatar'] ?? '';
    } else {
      print('  └─ No user found');
    }

    // Load data - preferences must be loaded first
    print('  └─ Starting data load...');
    _loadData();

    // Défilement continu du fil
    feedScrollController.addListener(_onScroll);

    print('✅ HOME CONTROLLER: onInit() COMPLETED');
    print('========================================');
    print('');
  }

  @override
  void onReady() {
    super.onReady();
    print('');
    print('========================================');
    print('🟢 HOME CONTROLLER: onReady() CALLED');
    print('========================================');
    print('  └─ Controller hashCode: ${hashCode}');
    print('  └─ TabController: ${tabController.hashCode}');
    print('  └─ Current tab: ${currentTabIndex.value}');
    print('========================================');
    print('');

    // Annonces (nouveaux produits, sponsoring) : rattrape l'enregistrement du
    // token et l'abonnement au topic s'ils ont échoué à la connexion. Sans
    // effet quand tout est déjà en place ; jamais attendu par l'écran.
    if (Get.isRegistered<FirebaseMessagingService>()) {
      unawaited(FirebaseMessagingService.to.ensureRegisteredAndSubscribed());
    }
  }

  /// Listener pour les changements de tab
  void _onTabChanged() {
    // Vérifier que le controller n'est pas disposé ET que le tabController existe
    if (_isDisposed) return;

    try {
      // Vérifier que l'index n'est pas en train de changer pour éviter les erreurs
      if (!tabController.indexIsChanging) {
        currentTabIndex.value = tabController.index;
      }
    } catch (e) {
      print('  └─ Error in _onTabChanged: $e');
    }
  }

  @override
  void onClose() {
    print('');
    print('========================================');
    print('🔴 HOME CONTROLLER: onClose() START');
    print('========================================');
    print('  └─ Controller hashCode: $hashCode');
    print('  └─ Disposing controllers...');

    // Marquer comme disposé AVANT de toucher aux controllers
    _isDisposed = true;
    markAsDisposed();

    // Remove listener avant de dispose - avec try-catch pour éviter les erreurs
    try {
      if (tabController.hasListeners) {
        tabController.removeListener(_onTabChanged);
      }
    } catch (e) {
      print('  └─ Error removing tabController listener: $e');
    }

    // Dispose dans l'ordre inverse de création avec protection
    try {
      tabController.dispose();
    } catch (e) {
      print('  └─ Error disposing tabController: $e');
    }

    try {
      if (bannerController.hasClients) {
        bannerController.dispose();
      }
    } catch (e) {
      print('  └─ Error disposing bannerController: $e');
    }

    try {
      feedScrollController.removeListener(_onScroll);
      feedScrollController.dispose();
    } catch (e) {
      print('  └─ Error disposing feedScrollController: $e');
    }

    super.onClose();

    print('✅ HOME CONTROLLER: onClose() COMPLETED');
    print('========================================');
    print('');
  }

  void _onScroll() {
    if (_isDisposed || !feedScrollController.hasClients) return;

    final position = feedScrollController.position;
    if (position.extentAfter < position.viewportDimension * 2) {
      loadMoreProducts();
    }
  }

  /// Après l'affichage d'une page : si elle ne remplit pas encore deux écrans
  /// d'avance, la suivante part sans attendre que l'utilisateur fasse défiler.
  void _keepFeedAhead() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  /// « Revenir en haut », proposé en fin de fil.
  void scrollFeedToTop() {
    if (!feedScrollController.hasClients) return;
    feedScrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
    );
  }

  /// Recharge les informations dépendantes de la session après une connexion
  /// effectuée depuis l'accueil invité, sans recréer le TabController.
  Future<void> refreshAuthState() async {
    if (_isDisposed) return;
    final user = ApiProvider.cachedUser;
    userName.value = user == null
        ? ''
        : '${user['first_name'] ?? ''} ${user['last_name'] ?? ''}'.trim();
    userAvatar.value = user?['avatar']?.toString() ?? '';
    await _loadData();
  }

  /// Load all data in correct order
  Future<void> _loadData() async {
    isInitialLoading.value = true;

    try {
      // Load preferences first, then categories (which need preferences)
      await _loadUserPreferences();
      await _loadCategories();

      // Load other data in parallel and wait for completion
      await Future.wait([
        _loadProducts(),
        _loadPasscolisOffers(),
        _loadFavoritesCount(),
        _loadBanners(),
      ]);

      _startBannerAutoScroll();
    } finally {
      // Marquer le chargement initial comme terminé
      isInitialLoading.value = false;
    }
    unawaited(_maybeShowPromoPopup());
  }

  /// Load user preferences from backend
  Future<void> _loadUserPreferences() async {
    // Ne pas charger les préférences si l'utilisateur n'est pas connecté
    if (!StorageService.isAuthenticated) {
      developer.log(
        'User not authenticated - skipping preferences load',
        name: 'HomeController',
      );
      return;
    }

    try {
      final response = await AuthService.getPreferences();
      if (response.success && response.data != null) {
        final preferences =
            response.data!['preferences'] as Map<String, dynamic>?;
        if (preferences != null && preferences['categories'] != null) {
          final categoriesList = preferences['categories'] as List;
          userPreferredCategorySlugs.value = categoriesList
              .map((slug) => slug.toString())
              .where((slug) => slug.isNotEmpty)
              .toList();

          developer.log(
            'User preferred categories loaded: ${userPreferredCategorySlugs.length} slugs',
            name: 'HomeController',
          );
          developer.log(
            'Preferred slugs: ${userPreferredCategorySlugs.take(5).join(", ")}...',
            name: 'HomeController',
          );
        }
      }
    } catch (e) {
      developer.log(
        'Failed to load user preferences',
        name: 'HomeController',
        error: e.toString(),
      );
      // Continue without preferences - will show all categories
    }
  }

  Future<void> _loadCategories() async {
    try {
      final response = await ProductService.getCategories();
      if (response.success && response.data != null) {
        final cats = response.data!['categories'] as List? ?? [];
        apiCategories.value = cats
            .map((c) => Map<String, dynamic>.from(c))
            .toList();

        // Build slug to ID mapping
        categorySlugToIdMap.clear();
        for (var cat in apiCategories) {
          final slug = cat['slug']?.toString();
          final id = cat['id'];
          if (slug != null && id != null) {
            categorySlugToIdMap[slug] = id is int
                ? id
                : int.tryParse(id.toString()) ?? 0;
          }
        }

        developer.log(
          'Categories loaded: ${apiCategories.length} categories',
          name: 'HomeController',
        );

        // Order categories based on user preferences
        _orderCategoriesByPreferences();
      }
    } catch (e) {
      developer.log(
        'Failed to load categories',
        name: 'HomeController',
        error: e.toString(),
      );
      // Use fallback categories
      categories.clear();
      categories.add('Tous');
      categories.addAll(['Vêtements', 'Électronique', 'Accessoires']);
    }
  }

  /// Order categories: preferred first, then others
  void _orderCategoriesByPreferences() {
    categories.clear();
    categories.add('Tous');

    if (userPreferredCategorySlugs.isEmpty) {
      // No preferences - show all categories in order
      for (var cat in apiCategories) {
        categories.add(cat['name'] ?? '');
      }
      developer.log(
        'No preferences - showing all ${apiCategories.length} categories',
        name: 'HomeController',
      );
    } else {
      // Add preferred categories first
      final preferredCats = <Map<String, dynamic>>[];
      final otherCats = <Map<String, dynamic>>[];

      for (var cat in apiCategories) {
        final catSlug = cat['slug']?.toString() ?? '';
        if (catSlug.isNotEmpty &&
            userPreferredCategorySlugs.contains(catSlug)) {
          preferredCats.add(cat);
        } else {
          otherCats.add(cat);
        }
      }

      // Sort preferred categories by user's preference order
      preferredCats.sort((a, b) {
        final aIndex = userPreferredCategorySlugs.indexOf(
          a['slug']?.toString() ?? '',
        );
        final bIndex = userPreferredCategorySlugs.indexOf(
          b['slug']?.toString() ?? '',
        );
        return aIndex.compareTo(bIndex);
      });

      // Add preferred categories
      for (var cat in preferredCats) {
        categories.add(cat['name'] ?? '');
      }

      // Add remaining categories
      for (var cat in otherCats) {
        categories.add(cat['name'] ?? '');
      }

      developer.log(
        'Categories ordered: ${preferredCats.length} preferred, ${otherCats.length} others',
        name: 'HomeController',
      );
    }
  }

  /// Charge la première page du fil (catalogue entier ou catégorie choisie).
  Future<void> _loadProducts() async {
    final generation = ++_feedGeneration;
    unawaited(_loadLowPriceProducts(generation));
    _currentPage = 1;
    hasMoreProducts.value = true;
    loadMoreFailed.value = false;
    isLoadingMore.value = false;
    isLoadingProducts.value = true;

    try {
      final response = await ProductService.getProducts(
        page: 1,
        categoryId: selectedCategoryId.value > 0
            ? selectedCategoryId.value
            : null,
      );
      if (generation != _feedGeneration) return;

      if (response.success && response.data != null) {
        final productsList = response.data!['products'] as List? ?? [];
        final pagination =
            response.data!['pagination'] as Map<String, dynamic>? ?? {};
        final all = productsList
            .map((p) => Map<String, dynamic>.from(p))
            .toList();

        // Annonces Asso Ads de la 1re page : la première en bandeau, les
        // suivantes en cartes horizontales juste dessous. Elles quittent le
        // fil pour ne pas s'afficher deux fois ; celles des pages suivantes
        // restent dans le fil, signalées « Annonce ».
        final ads = all.where((p) => p['is_sponsored'] == true).toList();
        sponsoredProducts.value = ads;
        products.value = all.where((p) => p['is_sponsored'] != true).toList();
        hasMoreProducts.value = pagination['has_more'] ?? false;

        developer.log(
          'Feed loaded: ${productsList.length} items (page 1, category_id: ${selectedCategoryId.value})',
          name: 'HomeController',
        );
      } else {
        products.clear();
        sponsoredProducts.clear();
        hasMoreProducts.value = false;
      }
    } catch (e) {
      developer.log(
        'Failed to load products',
        name: 'HomeController',
        error: e.toString(),
      );
    } finally {
      if (generation == _feedGeneration) {
        isLoadingProducts.value = false;
        _keepFeedAhead();
      }
    }
  }

  /// Page suivante du fil, ajoutée à la suite sans doublon.
  Future<void> loadMoreProducts() async {
    if (isLoadingProducts.value ||
        isLoadingMore.value ||
        loadMoreFailed.value ||
        !hasMoreProducts.value) {
      return;
    }

    final generation = _feedGeneration;
    final page = _currentPage + 1;
    isLoadingMore.value = true;

    try {
      final response = await ProductService.getProducts(
        page: page,
        categoryId: selectedCategoryId.value > 0
            ? selectedCategoryId.value
            : null,
      );
      if (generation != _feedGeneration) return;

      if (!response.success || response.data == null) {
        loadMoreFailed.value = true;
        return;
      }
      final productsList = response.data!['products'] as List? ?? [];
      final pagination =
          response.data!['pagination'] as Map<String, dynamic>? ?? {};

      // Un produit publié pendant la lecture décale les pages : le dernier de
      // la page précédente revient en tête de la suivante. On ne le répète pas.
      final seen = {
        for (final p in products)
          if (p['is_sponsored'] != true) p['id'],
      };
      products.addAll(
        productsList
            .map((p) => Map<String, dynamic>.from(p))
            .where((p) => p['is_sponsored'] == true || !seen.contains(p['id'])),
      );
      _currentPage = page;
      hasMoreProducts.value = pagination['has_more'] ?? false;
    } catch (e) {
      if (generation == _feedGeneration) loadMoreFailed.value = true;
      developer.log(
        'Failed to load more products',
        name: 'HomeController',
        error: e.toString(),
      );
    } finally {
      if (generation == _feedGeneration) {
        isLoadingMore.value = false;
        if (!loadMoreFailed.value) _keepFeedAhead();
      }
    }
  }

  /// « Réessayer » en bas du fil après un échec de chargement.
  void retryLoadMore() {
    loadMoreFailed.value = false;
    loadMoreProducts();
  }

  Future<void> _loadPasscolisOffers() async {
    if (!Get.isRegistered<DiaspoService>()) return;

    isLoadingPasscolis.value = true;

    try {
      final response = await Get.find<DiaspoService>().getOffers(perPage: 10);

      if (response['success'] == true) {
        final list = response['data']?['data'] as List? ?? [];
        passcolisOffers.value = list
            .map((json) => DiaspoOffer.fromJson(json))
            .where((offer) => offer.remainingKg > 0)
            .toList();

        developer.log(
          'Passcolis offers loaded: ${passcolisOffers.length} items',
          name: 'HomeController',
        );
      }
    } catch (e) {
      passcolisOffers.clear();
      developer.log(
        'Failed to load passcolis offers',
        name: 'HomeController',
        error: e.toString(),
      );
    } finally {
      isLoadingPasscolis.value = false;
    }
  }

  /// Nombre de favoris, pour la pastille du raccourci et de l'icône.
  ///
  /// Une seule ligne est demandée : seul le total de la pagination nous
  /// intéresse, pas les produits eux-mêmes. Un visiteur sans compte n'a pas
  /// de favoris, l'appel est donc inutile.
  Future<void> _loadFavoritesCount() async {
    if (!StorageService.isAuthenticated) {
      favoritesCount.value = 0;
      return;
    }

    try {
      final response = await ProductService.getFavorites(page: 1, perPage: 1);
      if (response.success && response.data != null) {
        final total = response.data!['pagination']?['total'];
        favoritesCount.value = total is int
            ? total
            : int.tryParse('$total') ??
                  (response.data!['products'] as List? ?? []).length;
      }
    } catch (e) {
      developer.log(
        'Failed to load favorites count',
        name: 'HomeController',
        error: e.toString(),
      );
    }
  }

  /// Publicités du carrousel et du fil. Sans publicité en cours, le
  /// carrousel garde ses visuels de bienvenue (fallbackBanners).
  Future<void> _loadBanners() async {
    final results = await Future.wait([
      PromoService.fetch(PromoPlacement.homeCarousel),
      PromoService.fetch(PromoPlacement.homeFeed),
    ]);
    if (_isDisposed) return;
    promoCarousel.assignAll(results[0]);
    promoFeed.assignAll(results[1]);
  }

  /// Pop-up publicitaire, une fois à l'ouverture de l'accueil. Un lien
  /// ouvert depuis l'extérieur passe avant : pas de pop-up par-dessus.
  Future<void> _maybeShowPromoPopup() async {
    if (_promoPopupChecked || _isDisposed) return;
    _promoPopupChecked = true;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (_isDisposed) return;
    if (Get.isRegistered<DeepLinkService>() &&
        Get.find<DeepLinkService>().hasPendingLink) {
      return;
    }
    await PromoPopup.showIfAny();
  }

  /// Ouvre la rubrique Immobilier dans le corps de l'accueil.
  void openRealEstate({String? initialRoute, Object? arguments}) {
    if (_isDisposed) return;
    realEstateInitialRoute = initialRoute;
    realEstateInitialArguments = arguments;
    if (tabController.index != 0) {
      tabController.index = 0;
      currentTabIndex.value = 0;
    }
    realEstateOpen.value = true;
  }

  void closeRealEstate() {
    realEstateInitialRoute = null;
    realEstateInitialArguments = null;
    realEstateOpen.value = false;
  }

  void handleTabTap(int index) {
    if (_isDisposed) return;
    // Un onglet touché pendant la visite de la rubrique y met fin.
    if (realEstateOpen.value) closeRealEstate();

    // Accueil (0), Recherche (1) et Grossiste (2) restent consultables sans
    // compte : ce sont les vitrines. Le suivi et le compte supposent une
    // identité.
    const protectedTabs = [3, 4];
    final tabFeatureNames = {
      3: 'home.feature.order_tracking'.tr,
      4: 'home.feature.your_account'.tr,
    };

    if (protectedTabs.contains(index) && AuthGuard.isGuest) {
      // L'utilisateur n'est pas connecté et essaie d'accéder à un tab protégé
      final context = Get.context;
      if (context != null) {
        AppDialogs.showLoginRequiredDialog(
          context,
          featureName: tabFeatureNames[index],
        );
      }
      // Rester sur le tab Accueil - avec protection contre dispose
      try {
        if (!_isDisposed && tabController.index != 0) {
          tabController.animateTo(0);
          currentTabIndex.value = 0;
        }
      } catch (e) {
        print('  └─ Error animating to tab 0: $e');
        currentTabIndex.value = 0;
      }
    } else {
      // Autoriser l'accès au tab
      currentTabIndex.value = index;
    }
  }

  /// Ouvre le même écran Commandes / Suivi que l'onglet Suivi de l'accueil.
  void openOrdersTab() {
    handleTabTap(3);
    if (currentTabIndex.value != 3) return;

    if (Get.isRegistered<MyOrderController>()) {
      Get.find<MyOrderController>().loadOrders(refresh: true);
    } else {
      Get.put(MyOrderController());
    }
    Get.find<TrackingController>().selectSection(0);

    if (tabController.index != 3) {
      tabController.animateTo(3);
    }
  }

  void _startBannerAutoScroll() {
    if (_isDisposed) return;

    safeDelayed(const Duration(seconds: 3), () {
      if (_isDisposed) return;

      final totalBanners = banners.isNotEmpty
          ? banners.length
          : fallbackBanners.length;
      final paused = bannerHovered || bannerPointersDown > 0;
      if (!paused && totalBanners > 0 && bannerController.hasClients) {
        int nextPage = (currentBannerIndex.value + 1) % totalBanners;
        safeAnimateToPage(
          bannerController,
          nextPage,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
        );
        currentBannerIndex.value = nextPage;
      }

      // Continue the loop
      if (!_isDisposed) {
        _startBannerAutoScroll();
      }
    });
  }

  void selectCategory(String category) {
    selectedCategory.value = category;

    if (category == 'Tous') {
      selectedCategoryId.value = 0;
    } else {
      final cat = apiCategories.firstWhereOrNull((c) => c['name'] == category);
      selectedCategoryId.value = cat?['id'] ?? 0;
    }
    _loadProducts();

    developer.log(
      'Category selected: $category (id: ${selectedCategoryId.value})',
      name: 'HomeController',
    );
  }

  void onProductTap(int index) {
    if (index < products.length) {
      final product = products[index];
      Get.toNamed('/product', arguments: product);
    }
  }

  Future<void> refreshProducts() async {
    await Future.wait([
      _loadBanners(),
      _loadProducts(),
      _loadPasscolisOffers(),
      _loadFavoritesCount(),
    ]);
  }

  /// Bascule sur l'onglet Recherche.
  ///
  /// Une bascule d'onglet, pas un `toNamed` : la recherche est une
  /// destination principale de la barre du bas. L'empiler en écran aurait
  /// masqué cette barre et fait apparaître une flèche de retour.
  void goToSearchTab({
    search_ctrl.SearchScope scope = search_ctrl.SearchScope.products,
  }) {
    if (_isDisposed) return;
    // Chaque raccourci de l'accueil choisit explicitement sa famille : un
    // précédent passage par Passcolis ne doit pas détourner « Voir tout »
    // des produits. Initialiser aussi le contrôleur si l'onglet est inédit.
    final search = Get.isRegistered<search_ctrl.SearchController>()
        ? Get.find<search_ctrl.SearchController>()
        : Get.put<search_ctrl.SearchController>(
            search_ctrl.SearchController(),
            permanent: true,
          );
    search.changeScope(scope);
    handleTabTap(1);
    try {
      if (tabController.index != currentTabIndex.value) {
        tabController.animateTo(currentTabIndex.value);
      }
    } catch (e) {
      developer.log(
        'Failed to animate to search tab',
        name: 'HomeController',
        error: e.toString(),
      );
    }
  }

  /// La bannière Passcolis ouvre la recherche sur l'onglet des trajets.
  void onSeeAllPasscolis() =>
      goToSearchTab(scope: search_ctrl.SearchScope.passcolis);

  /// Toggle favorite for a product
  Future<void> toggleFavorite(int productId) async {
    try {
      // Check authentication
      if (!StorageService.isAuthenticated) {
        AuthGuard.navigateIfAuthenticated(
          Get.context!,
          '/favorites',
          featureName: 'home.feature.favorites'.tr,
          useDialog: true,
        );
        return;
      }

      final response = await ProductService.toggleFavorite(productId);

      if (response.success) {
        final isFavorite = response.data?['is_favorite'] ?? false;
        final message =
            response.data?['message'] ??
            (isFavorite
                ? 'home.favorite.added'.tr
                : 'home.favorite.removed'.tr);

        // Update the is_favorite status in all product lists
        updateProductFavoriteStatus(productId, isFavorite);

        // La pastille suit immédiatement : rappeler l'API pour ±1 ferait
        // clignoter le compteur le temps de l'aller-retour.
        favoritesCount.value = (favoritesCount.value + (isFavorite ? 1 : -1))
            .clamp(0, 9999);

        AppFeedback.show(
          'home.success'.tr,
          message,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 2),
          backgroundColor: AppThemeSystem.successColor,
          colorText: Colors.white,
        );
      }
    } catch (e) {
      AppFeedback.show(
        'home.error'.tr,
        'home.favorite.error'.tr,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppThemeSystem.errorColor,
        colorText: Colors.white,
      );
    }
  }

  /// Update is_favorite status in all product lists (public for cross-controller sync)
  void updateProductFavoriteStatus(int productId, bool isFavorite) {
    // Update in products list
    final productIndex = products.indexWhere((p) => p['id'] == productId);
    if (productIndex != -1) {
      products[productIndex]['is_favorite'] = isFavorite;
      products.refresh();
    }

    // Et dans le bloc Asso Ads et la rangée « Petits prix »
    for (final list in [sponsoredProducts, lowPriceProducts]) {
      final index = list.indexWhere((p) => p['id'] == productId);
      if (index != -1) {
        list[index]['is_favorite'] = isFavorite;
        list.refresh();
      }
    }
  }

  /// Rangée « Petits prix » de la catégorie affichée. Un échec la laisse vide :
  /// le fil s'affiche sans elle.
  Future<void> _loadLowPriceProducts(int generation) async {
    try {
      final response = await ProductService.getProducts(
        page: 1,
        perPage: 10,
        sortBy: 'price',
        sortOrder: 'asc',
        categoryId: selectedCategoryId.value > 0
            ? selectedCategoryId.value
            : null,
      );
      if (generation != _feedGeneration) return;
      final list = response.success
          ? (response.data?['products'] as List? ?? [])
          : const [];
      lowPriceProducts.value = list
          .map((p) => Map<String, dynamic>.from(p))
          .where((p) => p['is_sponsored'] != true)
          .toList();
    } catch (e) {
      if (generation == _feedGeneration) lowPriceProducts.clear();
      developer.log(
        'Failed to load low price products',
        name: 'HomeController',
        error: e.toString(),
      );
    }
  }

  /// Refresh categories after preferences update
  Future<void> refreshCategories() async {
    await _loadUserPreferences();
    _orderCategoriesByPreferences();
  }

  /// Handle vendor mode navigation based on user status
  void handleVendorModeNavigation() {
    print('');
    print('========================================');
    print('🏪 HOME: VENDOR MODE NAVIGATION');
    print('========================================');

    final user = StorageService.getUser();

    if (user == null) {
      print('❌ HOME: No user found in storage');
      AppFeedback.show(
        'home.login_required'.tr,
        'home.vendor_login_required'.tr,
        snackPosition: SnackPosition.BOTTOM,
      );
      print('========================================');
      return;
    }

    print('👤 HOME: User found');
    print('  └─ Role: ${user.role}');
    print('  └─ Is Vendor: ${user.isVendor}');

    if (user.isVendor) {
      print('✅ HOME: User is already a vendor, navigating to dashboard');
      Get.toNamed(Routes.VENDOR_DASHBOARD);
    } else {
      print('📝 HOME: User is not a vendor, navigating to config');
      Get.toNamed(Routes.VENDOR_CONFIG);
    }

    print('========================================');
  }
}
