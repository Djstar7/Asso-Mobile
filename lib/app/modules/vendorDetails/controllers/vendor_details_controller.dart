import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../data/providers/shop_service.dart';
import '../../../data/providers/api_provider.dart';
import '../../../data/providers/currency_service.dart';
import '../../../core/values/constants.dart';
import '../../../core/utils/app_feedback.dart';

/// Critères de tri du catalogue d'une boutique.
enum ShopProductSort {
  recent('vendor_details.sort.recent'),
  priceAsc('vendor_details.sort.price_asc'),
  priceDesc('vendor_details.sort.price_desc'),
  nameAsc('vendor_details.sort.name_asc');

  const ShopProductSort(this.labelKey);

  /// Clé de traduction du libellé.
  final String labelKey;

  /// Libellé traduit, évalué à l'affichage.
  String get label => labelKey.tr;
}

typedef ShopPageLoader =
    Future<ApiResponse> Function(
      String shopId, {
      required int page,
      required String search,
      required String sort,
      required bool inStockOnly,
    });

class VendorDetailsController extends GetxController {
  VendorDetailsController({ShopPageLoader? loadShop})
    : _loadShop = loadShop ?? _defaultLoadShop;

  final ShopPageLoader _loadShop;
  final hasMoreProducts = false.obs;
  final isLoadingMore = false.obs;
  final loadMoreError = ''.obs;
  int _currentPage = 1;
  int _requestVersion = 0;
  bool _serverPagination = false;
  Timer? _searchDebounce;

  static Future<ApiResponse> _defaultLoadShop(
    String shopId, {
    required int page,
    required String search,
    required String sort,
    required bool inStockOnly,
  }) => ShopService.getPublicShop(
    shopId,
    page: page,
    search: search,
    sort: sort,
    inStockOnly: inStockOnly,
  );
  final RxBool isLoading = true.obs;
  final RxBool hasError = false.obs;
  final RxString errorMessage = ''.obs;

  final Rxn<Map<String, dynamic>> shopData = Rxn<Map<String, dynamic>>();
  final RxList<Map<String, dynamic>> products = <Map<String, dynamic>>[].obs;
  final Rxn<Map<String, dynamic>> shopStats = Rxn<Map<String, dynamic>>();

  /// Recherche dans le catalogue de la boutique.
  ///
  /// Une boutique bien fournie devient vite illisible à la seule molette :
  /// on cherche un produit précis, pas la vingtième vignette.
  final TextEditingController searchController = TextEditingController();
  final RxString query = ''.obs;
  final Rx<ShopProductSort> sort = ShopProductSort.recent.obs;

  /// N'afficher que ce qui est réellement commandable.
  final RxBool inStockOnly = false.obs;

  String? shopId;

  @override
  void onClose() {
    _searchDebounce?.cancel();
    _requestVersion++;
    searchController.dispose();
    super.onClose();
  }

  /// Catalogue après recherche, filtre et tri.
  List<Map<String, dynamic>> get visibleProducts {
    if (_serverPagination) return products.toList();
    final terms = query.value.trim().toLowerCase();
    final result = products.where((product) {
      if (inStockOnly.value && _stockOf(product) <= 0) return false;
      if (terms.isEmpty) return true;
      // La description compte aussi : on cherche souvent « bissap » ou
      // « piment » sans que le mot figure dans le nom du produit.
      final category = product['category'];
      final haystack = [
        product['name'],
        product['description'],
        // La catégorie arrive tantôt en objet, tantôt en simple libellé
        // selon l'endpoint : lire ['name'] à l'aveugle plantait sur le second.
        if (category is Map) category['name'] else category,
      ].whereType<Object>().map((v) => v.toString().toLowerCase()).join(' ');
      return haystack.contains(terms);
    }).toList();

    switch (sort.value) {
      case ShopProductSort.recent:
        break;
      case ShopProductSort.priceAsc:
        result.sort((a, b) => _priceOf(a).compareTo(_priceOf(b)));
      case ShopProductSort.priceDesc:
        result.sort((a, b) => _priceOf(b).compareTo(_priceOf(a)));
      case ShopProductSort.nameAsc:
        result.sort(
          (a, b) =>
              _nameOf(a).toLowerCase().compareTo(_nameOf(b).toLowerCase()),
        );
    }
    return result;
  }

  /// Vrai dès qu'une recherche ou un filtre restreint la liste.
  bool get hasActiveFilters =>
      query.value.trim().isNotEmpty || inStockOnly.value;

  void onSearchChanged(String value) {
    query.value = value;
    _searchDebounce?.cancel();
    _requestVersion++;
    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      fetchShopDetails,
    );
  }

  void clearSearch() {
    searchController.clear();
    query.value = '';
    fetchShopDetails();
  }

  void setSort(ShopProductSort value) {
    sort.value = value;
    fetchShopDetails();
  }

  void toggleInStockOnly() {
    inStockOnly.value = !inStockOnly.value;
    fetchShopDetails();
  }

  /// Remet le catalogue à plat, recherche comprise.
  void resetFilters() {
    searchController.clear();
    query.value = '';
    inStockOnly.value = false;
    sort.value = ShopProductSort.recent;
    fetchShopDetails();
  }

  static double _priceOf(Map<String, dynamic> product) {
    return CurrencyService.productPriceXaf(product) ?? 0;
  }

  static num _stockOf(Map<String, dynamic> product) {
    final raw = product['stock'] ?? 0;
    if (raw is num) return raw;
    return num.tryParse('$raw') ?? 0;
  }

  static String _nameOf(Map<String, dynamic> product) =>
      product['name']?.toString() ?? '';

  @override
  void onInit() {
    super.onInit();

    // Get shop ID from arguments
    final args = Get.arguments as Map<String, dynamic>?;
    shopId = args?['shop_id']?.toString();

    if (shopId != null) {
      fetchShopDetails();
    } else {
      hasError.value = true;
      errorMessage.value = 'vendor_details.errors.invalid_shop_id'.tr;
      isLoading.value = false;
    }
  }

  String get _apiSort => switch (sort.value) {
    ShopProductSort.recent => 'recent',
    ShopProductSort.priceAsc => 'price_asc',
    ShopProductSort.priceDesc => 'price_desc',
    ShopProductSort.nameAsc => 'name_asc',
  };

  void _applyPage(Map<String, dynamic> body, {required bool append}) {
    final shop = Map<String, dynamic>.from(body['shop'] as Map);
    final items = (shop['products'] as List? ?? [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    if (append) {
      final existingIds = products.map((item) => '${item['id']}').toSet();
      products.addAll(items.where((item) => existingIds.add('${item['id']}')));
    } else {
      shopData.value = shop;
      shopStats.value = body['stats'] is Map
          ? Map<String, dynamic>.from(body['stats'] as Map)
          : null;
      products.assignAll(items);
    }
    final pagination = body['pagination'];
    _serverPagination = pagination is Map;
    _currentPage = pagination is Map
        ? int.tryParse('${pagination['current_page']}') ?? 1
        : 1;
    hasMoreProducts.value = pagination is Map && pagination['has_more'] == true;
  }

  Future<void> fetchShopDetails() async {
    final id = shopId;
    if (id == null) return;
    _searchDebounce?.cancel();
    final version = ++_requestVersion;
    // Garder la recherche et son focus pendant le rechargement du catalogue.
    isLoading.value = shopData.value == null;
    isLoadingMore.value = !isLoading.value;
    hasError.value = false;
    errorMessage.value = '';
    loadMoreError.value = '';
    try {
      final response = await _loadShop(
        id,
        page: 1,
        search: query.value,
        sort: _apiSort,
        inStockOnly: inStockOnly.value,
      );
      if (isClosed || version != _requestVersion) return;
      if (response.success && response.data?['shop'] is Map) {
        _applyPage(response.data!, append: false);
      } else {
        hasError.value = true;
        errorMessage.value = response.message.isNotEmpty
            ? response.message
            : 'vendor_details.errors.load_failed'.tr;
      }
    } catch (_) {
      if (isClosed || version != _requestVersion) return;
      hasError.value = true;
      errorMessage.value = 'vendor_details.errors.loading_error'.tr;
    } finally {
      if (!isClosed && version == _requestVersion) {
        isLoading.value = false;
        isLoadingMore.value = false;
      }
    }
  }

  Future<void> loadMoreProducts() async {
    final id = shopId;
    if (id == null ||
        isLoading.value ||
        isLoadingMore.value ||
        (_searchDebounce?.isActive ?? false) ||
        !hasMoreProducts.value) {
      return;
    }
    final version = _requestVersion;
    isLoadingMore.value = true;
    loadMoreError.value = '';
    try {
      final response = await _loadShop(
        id,
        page: _currentPage + 1,
        search: query.value,
        sort: _apiSort,
        inStockOnly: inStockOnly.value,
      );
      if (isClosed || version != _requestVersion) return;
      if (response.success && response.data?['shop'] is Map) {
        _applyPage(response.data!, append: true);
      } else {
        loadMoreError.value = response.message.isNotEmpty
            ? response.message
            : 'vendor_details.errors.load_failed'.tr;
      }
    } catch (_) {
      if (!isClosed && version == _requestVersion) {
        loadMoreError.value = 'vendor_details.errors.loading_error'.tr;
      }
    } finally {
      if (!isClosed && version == _requestVersion) isLoadingMore.value = false;
    }
  }

  Future<void> copyShopLink() async {
    final id = shopId;
    if (id == null || id.isEmpty) return;
    final url = AppConstants.shopUrl(id);
    await Clipboard.setData(ClipboardData(text: url));
    if (!isClosed) {
      AppFeedback.show('vendor_details.link_copied'.tr, url);
    }
  }

  void onProductTap(Map<String, dynamic> product) {
    // Navigate to product details
    Get.toNamed('/product', arguments: product);
  }

  Future<void> refreshShopDetails() async {
    await fetchShopDetails();
  }

  // ================================
  // CURRENCY FORMATTING
  // ================================

  /// Format price with user's currency
  String formatPrice(double amountXaf, {bool showSymbol = true}) {
    return CurrencyService.formatFromPivot(amountXaf, showSymbol: showSymbol);
  }

  /// Get currency symbol
  String get currencySymbol {
    if (!Get.isRegistered<CurrencyService>()) {
      return 'FCFA';
    }
    return CurrencyService.to.currencySymbol;
  }
}
