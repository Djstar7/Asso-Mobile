import 'package:image_picker/image_picker.dart' show XFile;
import '../../core/values/constants.dart';
import 'api_provider.dart';

class ShopService {
  /// Get shop information for the authenticated vendor
  static Future<ApiResponse> getShop() async {
    print('');
    print('========================================');
    print('🏪 SHOP SERVICE: Get Shop START');
    print('========================================');
    print('🌐 SHOP SERVICE: Calling API...');
    print('  └─ Endpoint: ${AppConstants.vendorShopUrl}');

    try {
      final response = await ApiProvider.get(AppConstants.vendorShopUrl);

      print('✅ SHOP SERVICE: API call completed');
      print('  └─ Success: ${response.success}');
      print('  └─ Status: ${response.statusCode}');
      print('========================================');

      return response;
    } catch (e, stackTrace) {
      print('💥 SHOP SERVICE: Exception!');
      print('  └─ Error: $e');
      print('  └─ Stack trace:');
      print(stackTrace.toString().split('\n').take(3).join('\n'));
      print('========================================');
      rethrow;
    }
  }

  /// Update shop information
  static Future<ApiResponse> updateShop({
    String? shopName,
    String? shopDescription,
    String? shopAddress,
    String? shopCity,
    String? shopCountry,
    String? shopPhone,
    double? shopLatitude,
    double? shopLongitude,
    List<String>? categories,
    XFile? shopLogo,
    // translations[en][name|description] : version anglaise facultative.
    Map<String, String> translationFields = const {},
  }) async {
    print('');
    print('========================================');
    print('🏪 SHOP SERVICE: Update Shop START');
    print('========================================');

    // Build fields map
    final Map<String, String> fields = {};

    print('📦 SHOP SERVICE: Building fields...');
    if (shopName != null) fields['shop_name'] = shopName;
    if (shopDescription != null) fields['shop_description'] = shopDescription;
    if (shopAddress != null) fields['shop_address'] = shopAddress;
    // Toujours envoyés ensemble : le serveur recalcule sinon depuis l'adresse.
    if (shopCity != null || shopCountry != null) {
      fields['shop_city'] = shopCity ?? '';
      fields['shop_country'] = shopCountry ?? '';
    }
    if (shopPhone != null) fields['shop_phone'] = shopPhone;
    if (shopLatitude != null) fields['shop_latitude'] = shopLatitude.toString();
    if (shopLongitude != null) {
      fields['shop_longitude'] = shopLongitude.toString();
    }

    // Add categories as array
    if (categories != null && categories.isNotEmpty) {
      print('  └─ Adding ${categories.length} categories');
      for (int i = 0; i < categories.length; i++) {
        fields['categories[$i]'] = categories[i];
      }
    } else if (categories != null) {
      // Un tableau vide ne s'écrit pas en multipart : le champ vide dit au
      // serveur de retirer toutes les catégories (null = ne pas y toucher).
      fields['categories'] = '';
    }

    fields.addAll(translationFields);

    print('  └─ Total fields: ${fields.length}');

    // Build media files map (XFile) — compatible web ET mobile.
    final Map<String, XFile> mediaFiles = {};
    if (shopLogo != null) {
      mediaFiles['shop_logo'] = shopLogo;
      print('  └─ Shop logo: ${shopLogo.name}');
    }
    print('  └─ Total files: ${mediaFiles.length}');

    // Laravel doesn't parse multipart for PUT, so use POST with _method=PUT
    fields['_method'] = 'PUT';

    print('🌐 SHOP SERVICE: Calling API (multipart)...');
    print('  └─ Endpoint: ${AppConstants.vendorShopUrl}');
    print('  └─ Method: POST with _method=PUT (Laravel method spoofing)');

    try {
      // Use multipart for file uploads with POST (method spoofing for PUT)
      final response = await ApiProvider.multipart(
        AppConstants.vendorShopUrl,
        fields: fields,
        mediaFiles: mediaFiles.isNotEmpty ? mediaFiles : null,
        method: 'POST', // Changed from PUT to POST
      );

      print('✅ SHOP SERVICE: API call completed');
      print('  └─ Success: ${response.success}');
      print('  └─ Status: ${response.statusCode}');
      print('========================================');

      return response;
    } catch (e, stackTrace) {
      print('💥 SHOP SERVICE: Exception!');
      print('  └─ Error: $e');
      print('  └─ Stack trace:');
      print(stackTrace.toString().split('\n').take(3).join('\n'));
      print('========================================');
      rethrow;
    }
  }

  /// Get all shops for the authenticated vendor
  static Future<ApiResponse> getShops() async {
    print('');
    print('========================================');
    print('🏪 SHOP SERVICE: Get Shops START');
    print('========================================');
    print('🌐 SHOP SERVICE: Calling API...');
    print('  └─ Endpoint: ${AppConstants.vendorShopsUrl}');

    try {
      final response = await ApiProvider.get(AppConstants.vendorShopsUrl);

      print('✅ SHOP SERVICE: API call completed');
      print('  └─ Success: ${response.success}');
      print('  └─ Status: ${response.statusCode}');
      print('========================================');

      return response;
    } catch (e, stackTrace) {
      print('💥 SHOP SERVICE: Exception!');
      print('  └─ Error: $e');
      print('  └─ Stack trace:');
      print(stackTrace.toString().split('\n').take(3).join('\n'));
      print('========================================');
      rethrow;
    }
  }

  /// Get public shop information by ID
  static Future<ApiResponse> getPublicShop(
    String shopId, {
    int page = 1,
    int perPage = 20,
    String search = '',
    String sort = 'recent',
    bool inStockOnly = false,
  }) async {
    print('');
    print('========================================');
    print('🏪 SHOP SERVICE: Get Public Shop START');
    print('========================================');
    print('🌐 SHOP SERVICE: Calling API...');
    print('  └─ Endpoint: ${AppConstants.publicShopUrl}/$shopId');

    try {
      final path = Uri(
        path: '${AppConstants.publicShopUrl}/$shopId',
        queryParameters: {
          'page': '$page',
          'per_page': '$perPage',
          if (search.trim().isNotEmpty) 'q': search.trim(),
          'sort': sort,
          'in_stock': inStockOnly ? '1' : '0',
        },
      );
      final response = await ApiProvider.get(path.toString());

      print('✅ SHOP SERVICE: API call completed');
      print('  └─ Success: ${response.success}');
      print('  └─ Status: ${response.statusCode}');
      print('========================================');

      return response;
    } catch (e, stackTrace) {
      print('💥 SHOP SERVICE: Exception!');
      print('  └─ Error: $e');
      print('  └─ Stack trace:');
      print(stackTrace.toString().split('\n').take(3).join('\n'));
      print('========================================');
      rethrow;
    }
  }

  /// Demande de changement d'emplacement : la boutique ne bouge qu'une fois la
  /// demande validée par ASSO. Renvoyer une demande remplace celle en attente.
  static Future<ApiResponse> createLocationRequest({
    required double latitude,
    required double longitude,
    required String address,
    String? city,
    String? country,
    String? reason,
  }) {
    return ApiProvider.post(
      '${AppConstants.vendorShopUrl}/location-requests',
      body: {
        'latitude': latitude,
        'longitude': longitude,
        'address': address,
        if (city != null && city.isNotEmpty) 'city': city,
        if (country != null && country.isNotEmpty) 'country': country,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
  }

  /// Livraison gratuite sur toute la boutique du vendeur.
  static Future<ApiResponse> updateFreeDelivery(bool freeDelivery) {
    return ApiProvider.put(
      '${AppConstants.vendorShopUrl}/free-delivery',
      body: {'free_delivery': freeDelivery},
    );
  }

  /// Get location change requests for the authenticated vendor's shop
  static Future<ApiResponse> getLocationRequests() async {
    print('');
    print('========================================');
    print('📍 SHOP SERVICE: Get Location Requests START');
    print('========================================');
    print('🌐 SHOP SERVICE: Calling API...');
    print('  └─ Endpoint: ${AppConstants.vendorShopUrl}/location-requests');

    try {
      final response = await ApiProvider.get(
        '${AppConstants.vendorShopUrl}/location-requests',
      );

      print('✅ SHOP SERVICE: API call completed');
      print('  └─ Success: ${response.success}');
      print('  └─ Status: ${response.statusCode}');
      print('========================================');

      return response;
    } catch (e, stackTrace) {
      print('💥 SHOP SERVICE: Exception!');
      print('  └─ Error: $e');
      print('  └─ Stack trace:');
      print(stackTrace.toString().split('\n').take(3).join('\n'));
      print('========================================');
      rethrow;
    }
  }
}
