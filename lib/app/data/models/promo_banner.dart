/// Emplacements où l'admin place une publicité.
enum PromoPlacement {
  homeCarousel('home_carousel'),
  homeFeed('home_feed'),
  immoTop('immo_top'),
  immoFeed('immo_feed');

  const PromoPlacement(this.api);

  final String api;
}

/// Publicité (affiche ou vidéo) servie par `GET /v1/banners`.
class PromoBanner {
  const PromoBanner({
    required this.id,
    this.title,
    this.subtitle,
    this.imageUrl,
    this.videoUrl,
    this.videoAspectRatio,
    this.showPopup = false,
    this.targetType = 'none',
    this.targetId,
    this.link,
    this.ctaLabel,
  });

  final int id;
  final String? title;
  final String? subtitle;

  /// Affiche, ou image d'attente d'une vidéo.
  final String? imageUrl;

  /// Vidéo (version complète, avec le son) ; null pour une affiche.
  final String? videoUrl;
  final double? videoAspectRatio;

  final bool showPopup;

  /// none, product, shop, immo_home, diaspo_home, immo_listing, immo_cabinet, url.
  final String targetType;
  final int? targetId;
  final String? link;
  final String? ctaLabel;

  bool get isVideo => videoUrl != null && videoUrl!.isNotEmpty;

  /// Clé du texte du bouton quand l'admin n'en a pas saisi : la pub d'un
  /// produit invite à le commander, celle d'une annonce à la voir.
  String get defaultCtaKey => switch (targetType) {
    'product' => 'promo.order',
    'immo_listing' => 'promo.see_listing',
    'immo_home' => 'promo.see_real_estate',
    'diaspo_home' => 'promo.see_diaspo',
    _ => 'promo.discover',
  };

  bool get hasTarget => switch (targetType) {
    'product' || 'shop' || 'immo_listing' || 'immo_cabinet' => targetId != null,
    'url' => link != null && link!.isNotEmpty,
    'immo_home' || 'diaspo_home' => true,
    _ => false,
  };

  static String? _text(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }

  factory PromoBanner.fromJson(Map<String, dynamic> json) {
    final video = json['video'] is Map
        ? Map<String, dynamic>.from(json['video'] as Map)
        : null;
    final link = _text(json['link']);
    // Ancienne API : un lien sans type de destination.
    final targetType =
        _text(json['target_type']) ?? (link != null ? 'url' : 'none');

    return PromoBanner(
      id: (json['id'] as num).toInt(),
      title: _text(json['title']),
      subtitle: _text(json['subtitle']),
      imageUrl: _text(json['image']) ?? _text(video?['poster_url']),
      videoUrl: _text(video?['url']),
      videoAspectRatio: (video?['aspect_ratio'] as num?)?.toDouble(),
      showPopup: json['show_popup'] == true,
      targetType: targetType,
      targetId: (json['target_id'] as num?)?.toInt(),
      link: link,
      ctaLabel: _text(json['cta_label']),
    );
  }

  /// Liste tolérante : une entrée illisible est ignorée, pas toute la liste.
  static List<PromoBanner> listFrom(Object? raw) {
    if (raw is! List) return const [];
    final result = <PromoBanner>[];
    for (final item in raw) {
      if (item is! Map) continue;
      try {
        final banner = PromoBanner.fromJson(Map<String, dynamic>.from(item));
        if (banner.imageUrl != null || banner.isVideo) result.add(banner);
      } catch (_) {
        // Entrée mal formée : ignorée.
      }
    }
    return result;
  }
}
