import 'package:asso/app/core/utils/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/utils/app_design.dart';
import '../../../core/utils/app_theme_system.dart';
import '../../../core/utils/auth_guard.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/product_video_player.dart';
import '../../../data/models/real_estate_models.dart';
import '../../../data/providers/real_estate_service.dart';
import '../immo_actions.dart';
import '../immo_nav.dart';
import '../controllers/immo_home_controller.dart';
import '../widgets/immo_lot_payment.dart';
import '../widgets/immo_quote_sheet.dart';
import '../widgets/immo_sheets.dart';
import '../widgets/immo_widgets.dart';
import 'immo_reserve_view.dart';
import 'immo_room_tour_view.dart';

/// Fiche d'une maison ou d'un terrain (captures Studapart 10 à 21).
///
/// Avant paiement, le bailleur, l'adresse exacte et le point GPS restent
/// masqués : la fiche le dit, et propose de parler à ASSO.
class ImmoListingView extends StatefulWidget {
  const ImmoListingView({super.key, required this.listingId});

  final int listingId;

  @override
  State<ImmoListingView> createState() => _ImmoListingViewState();
}

class _ImmoListingViewState extends State<ImmoListingView> {
  RealEstateListing? _listing;
  bool _loading = true;
  int? _unitId;

  /// Terrain vendu au morceau : nombre de morceaux du lot choisi, ou tout le terrain.
  int _quantity = 1;
  bool _whole = false;
  bool _descriptionExpanded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final listing = await RealEstateService.listing(widget.listingId);
    if (!mounted) return;
    setState(() {
      _listing = listing;
      _loading = false;
      final units = listing?.units ?? const [];
      final available = units.where((u) => u.isAvailable).toList()
        ..sort((a, b) => a.price.compareTo(b.price));
      _unitId = available.isNotEmpty
          ? available.first.id
          : (units.isNotEmpty ? units.first.id : null);
      _quantity = 1;
      _whole = false;
    });
  }

  RealEstateUnit? get _unit =>
      _listing?.units.firstWhereOrNull((u) => u.id == _unitId);

  ImmoLotChoice get _choice => _listing?.isLand ?? false
      ? ImmoLotChoice(quantity: _quantity, whole: _whole)
      : ImmoLotChoice.single;

  void _selectUnit(RealEstateUnit unit) => setState(() {
    if (_unitId != unit.id) _quantity = 1;
    _unitId = unit.id;
    _whole = false;
  });

  void _openTour({int roomIndex = 0}) {
    final listing = _listing!;
    final rooms = listing.roomsTour.where((r) => r.media.isNotEmpty).toList();
    if (rooms.isEmpty) return;
    ImmoNav.push(
      ImmoNav.tour,
      arguments: ImmoRoomTourArgs(
        title: listing.title,
        rooms: rooms,
        initialIndex: roomIndex,
      ),
    );
  }

  void _openGallery(int index) {
    final listing = _listing!;
    final rooms = listing.roomsTour.where((r) => r.media.isNotEmpty).toList();
    if (rooms.isNotEmpty) {
      _openTour();
      return;
    }
    final media = listing.media.where((m) => !m.isVideo).toList();
    if (media.isEmpty) return;
    ImmoNav.push(
      ImmoNav.tour,
      arguments: ImmoRoomTourArgs(
        title: listing.title,
        rooms: [
          RealEstateTourRoom(
            id: 0,
            kind: 'other',
            label: 'immo.detail.photos'.tr,
            media: listing.media,
          ),
        ],
        initialIndex: 0,
        initialMedia: index,
      ),
    );
  }

  /// Récapitulatif des montants, puis parcours de réservation (compte requis).
  void _reserve(
    RealEstateListing listing,
    RealEstateUnit? unit, [
    ImmoLotChoice choice = ImmoLotChoice.single,
  ]) {
    if (listing.isSale) {
      ImmoActions.contactAsso(context, listing);
      return;
    }
    if (listing.isOwnListing) {
      AppFeedback.show(
        'immo.reserve.own_listing_title'.tr,
        'immo.reserve.own_listing_message'.tr,
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    AuthGuard.requireAuth(
      context,
      featureName: 'immo.feature.reserve'.tr,
      onAuthenticated: () => showImmoQuoteSheet(
        context,
        listing: listing,
        unit: unit,
        choice: choice,
        onContinue: (advanceMonths) => ImmoNav.push(
          ImmoNav.reserve,
          arguments: ImmoReserveArgs(
            listing: listing,
            unit: unit,
            advanceMonths: advanceMonths,
            choice: choice,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final listing = _listing;

    if (_loading) {
      return Scaffold(
        backgroundColor: context.ds.canvas,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (listing == null) {
      return Scaffold(
        backgroundColor: context.ds.canvas,
        body: AppEmptyState(
          icon: Icons.home_work_outlined,
          title: 'immo.detail.not_found'.tr,
          actionLabel: 'immo.home.retry'.tr,
          onAction: _load,
        ),
      );
    }

    final gutter = context.ds.gutter;
    final video = listing.presentationVideo;

    return Scaffold(
      backgroundColor: context.ds.canvas,
      bottomNavigationBar: _BottomBar(
        listing: listing,
        unit: _unit,
        choice: _choice,
        onContact: () => ImmoActions.contactAsso(context, listing),
        onReserve: () => _reserve(listing, _unit, _choice),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppDesign.accent,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _Header(
                listing: listing,
                onTour: _openTour,
                onPhoto: _openGallery,
                onFavorite: () async {
                  await ImmoActions.toggleFavorite(context, listing);
                  if (mounted) setState(() {});
                },
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                gutter,
                AppDesign.space4,
                gutter,
                AppDesign.space8,
              ),
              sliver: SliverList.list(
                children: [
                  _Intro(listing: listing),
                  if (listing.isOwnListing) ...[
                    const SizedBox(height: AppDesign.space3),
                    AppCard(
                      color: context.ds.surfaceMuted,
                      padding: const EdgeInsets.all(AppDesign.space4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: context.ds.textSecondary,
                          ),
                          const SizedBox(width: AppDesign.space3),
                          Expanded(
                            child: Text(
                              'immo.detail.own_listing_notice'.tr,
                              style: context.textStyle(
                                FontSizeType.body2,
                                color: context.ds.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (video != null) ...[
                    const SizedBox(height: AppDesign.space4),
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppDesign.space4,
                              AppDesign.space4,
                              AppDesign.space4,
                              AppDesign.space3,
                            ),
                            child: Text(
                              'immo.detail.property_video'.tr,
                              style: context.textStyle(
                                FontSizeType.subtitle1,
                                fontWeight: FontWeight.w700,
                                color: context.ds.textPrimary,
                              ),
                            ),
                          ),
                          AspectRatio(
                            aspectRatio: 16 / 9,
                            child: ProductGalleryVideo(
                              key: ValueKey(
                                'immo-listing-video-${listing.id}-${video.id}',
                              ),
                              url: video.url,
                              active: true,
                              poster: video.posterUrl == null
                                  ? ColoredBox(
                                      color: context.ds.surfaceMuted,
                                      child: const Center(
                                        child: Icon(
                                          Icons.play_circle_outline_rounded,
                                          size: 56,
                                          color: AppDesign.accent,
                                        ),
                                      ),
                                    )
                                  : AppNetworkImage(
                                      url: video.posterUrl!,
                                      decodeSize: Size(
                                        MediaQuery.sizeOf(context).width,
                                        MediaQuery.sizeOf(context).width *
                                            9 /
                                            16,
                                      ),
                                      fit: BoxFit.cover,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (listing.promoText?.isNotEmpty ?? false) ...[
                    const SizedBox(height: AppDesign.space4),
                    _PromoCard(text: listing.promoText!),
                  ],
                  const SizedBox(height: AppDesign.space4),
                  AppCard(
                    padding: const EdgeInsets.all(AppDesign.space4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (listing.highlights.isNotEmpty) ...[
                          _SectionTitle('immo.detail.highlights'.tr),
                          for (final a in listing.highlights)
                            _HighlightTile(amenity: a),
                          const Divider(height: AppDesign.space8),
                        ],
                        _SectionTitle('immo.detail.description'.tr),
                        _Description(
                          text: listing.description ?? '',
                          expanded: _descriptionExpanded,
                          onToggle: () => setState(
                            () => _descriptionExpanded = !_descriptionExpanded,
                          ),
                        ),
                        const Divider(height: AppDesign.space8),
                        _SectionTitle(
                          listing.isLand
                              ? 'immo.detail.access_land'.tr
                              : 'immo.detail.access'.tr,
                        ),
                        _AccessList(listing: listing),
                        if (listing.equipments.isNotEmpty) ...[
                          const Divider(height: AppDesign.space8),
                          _AmenityGroup(
                            title: 'immo.detail.equipments'.tr,
                            items: listing.equipments,
                          ),
                        ],
                        if (listing.services.isNotEmpty) ...[
                          const Divider(height: AppDesign.space8),
                          _AmenityGroup(
                            title: 'immo.detail.services'.tr,
                            items: listing.services,
                          ),
                        ],
                        const Divider(height: AppDesign.space8),
                        _SectionTitle('immo.detail.location'.tr),
                        _Location(listing: listing),
                      ],
                    ),
                  ),
                  if (!listing.isSale &&
                      (listing.units.length > 1 ||
                          listing.isLand && listing.units.isNotEmpty)) ...[
                    const SizedBox(height: AppDesign.space6),
                    Text(
                      listing.isLand
                          ? 'immo.detail.lots'.tr
                          : 'immo.detail.units'.tr,
                      style: context.textStyle(
                        FontSizeType.h6,
                        fontWeight: FontWeight.w800,
                        color: context.ds.textPrimary,
                      ),
                    ),
                    if (listing.isSoldPerLot) ...[
                      const SizedBox(height: AppDesign.space1),
                      Text(
                        'immo.detail.one_payment_one_lot'.tr,
                        style: context.textStyle(
                          FontSizeType.body2,
                          color: context.ds.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppDesign.space3),
                    if (listing.subdivision?.canBuyWhole ?? false) ...[
                      Wrap(
                        spacing: AppDesign.space2,
                        children: [
                          ImmoFilterChip(
                            label: 'immo.lots.mode_single'.tr,
                            selected: !_whole,
                            trailing: null,
                            onTap: () => setState(() => _whole = false),
                          ),
                          ImmoFilterChip(
                            label: 'immo.lots.mode_whole'.tr,
                            selected: _whole,
                            trailing: null,
                            onTap: () => setState(() => _whole = true),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppDesign.space3),
                    ],
                    if (_whole && listing.subdivision?.wholePayment != null)
                      _WholeLandCard(
                        subdivision: listing.subdivision!,
                        onReserve: listing.isOwnListing
                            ? null
                            : () => _reserve(listing, null, _choice),
                        onContact: () =>
                            ImmoActions.contactAsso(context, listing),
                      )
                    else
                      for (final unit in listing.units) ...[
                        _UnitCard(
                          listing: listing,
                          unit: unit,
                          selected: unit.id == _unitId,
                          quantity: unit.id == _unitId ? _quantity : 1,
                          onQuantity: listing.isLand && unit.unitsAvailable > 1
                              ? (v) => setState(() => _quantity = v)
                              : null,
                          onSelect: unit.isAvailable
                              ? () => _selectUnit(unit)
                              : null,
                          onReserve: unit.isAvailable && !listing.isOwnListing
                              ? () {
                                  _selectUnit(unit);
                                  _reserve(listing, unit, _choice);
                                }
                              : null,
                          onContact: () =>
                              ImmoActions.contactAsso(context, listing),
                        ),
                        const SizedBox(height: AppDesign.space3),
                      ],
                  ],
                  const SizedBox(height: AppDesign.space4),
                  if (!listing.isSale) _Protection(listing: listing),
                  const SizedBox(height: AppDesign.space4),
                  if (!listing.isLand && listing.netPayeeKind != 'cabinet')
                    _OwnerCard(
                      listing: listing,
                      onContact: () =>
                          ImmoActions.contactAsso(context, listing),
                    ),
                  const SizedBox(height: AppDesign.space4),
                  Text(
                    'immo.detail.reference'.trParams({
                      'reference': listing.reference,
                    }),
                    style: context.textStyle(
                      FontSizeType.body2,
                      color: context.ds.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.space3),
      child: Text(
        text,
        style: context.textStyle(
          FontSizeType.subtitle1,
          fontWeight: FontWeight.w700,
          color: context.ds.textPrimary,
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.listing,
    required this.onTour,
    required this.onPhoto,
    required this.onFavorite,
  });

  final RealEstateListing listing;
  final VoidCallback onTour;
  final ValueChanged<int> onPhoto;
  final VoidCallback onFavorite;

  @override
  Widget build(BuildContext context) {
    final images = listing.media
        .where((m) => !m.isVideo)
        .map((m) => m.url)
        .toList();
    final hasTour = listing.roomsTour.any((r) => r.media.isNotEmpty);

    return ImmoPhotoCarousel(
      images: images.isEmpty ? listing.images : images,
      height: 300,
      onTap: onPhoto,
      overlay: [
        Positioned(
          top: AppDesign.space3,
          right: AppDesign.space3,
          child: ImmoFavoriteButton(
            isFavorite: listing.isFavorite,
            onPressed: onFavorite,
          ),
        ),
        if (hasTour)
          Positioned(
            left: 0,
            right: 0,
            bottom: AppDesign.space6,
            child: Center(
              child: Material(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(AppDesign.radiusPill),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppDesign.radiusPill),
                  onTap: onTour,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDesign.space4,
                      vertical: AppDesign.space2 + 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.view_carousel_rounded,
                          color: AppDesign.accent,
                        ),
                        const SizedBox(width: AppDesign.space2),
                        Text(
                          'immo.detail.room_tour_cta'.tr,
                          style: context.textStyle(
                            FontSizeType.body1,
                            fontWeight: FontWeight.w700,
                            color: AppDesign.neutral900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (listing.video != null)
          Positioned(
            bottom: AppDesign.space2,
            right: AppDesign.space3,
            child: ImmoPhotoTag(
              label: 'immo.card.video'.tr,
              icon: Icons.play_circle_outline_rounded,
            ),
          ),
      ],
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.listing});

  final RealEstateListing listing;

  @override
  Widget build(BuildContext context) {
    final meta = <String>[
      if (!listing.isLand && !listing.isSale)
        listing.furnished
            ? 'immo.card.furnished'.tr
            : 'immo.card.unfurnished'.tr,
      if (immoRoomsLabel(listing).isNotEmpty && !listing.isLand)
        immoRoomsLabel(listing),
      if (listing.surfaceLabel != null) listing.surfaceLabel!,
      if (immoTotalSurface(listing) case final total?)
        '${'immo.land.total_surface'.tr} : $total',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          listing.isLand
              ? immoKindLabel(listing)
              : listing.isSale
              ? 'immo.card.house_for_sale'.tr
              : 'immo.detail.for_rent'.trParams({
                  'kind': immoKindLabel(listing),
                }),
          style: context.textStyle(
            FontSizeType.body2,
            color: context.ds.textSecondary,
          ),
        ),
        const SizedBox(height: AppDesign.space1),
        Text(
          listing.title,
          style: context.textStyle(
            FontSizeType.h5,
            fontWeight: FontWeight.w800,
            color: context.ds.textPrimary,
          ),
        ),
        const SizedBox(height: AppDesign.space1),
        Row(
          children: [
            Icon(
              Icons.location_on_outlined,
              size: 18,
              color: context.ds.textSecondary,
            ),
            const SizedBox(width: AppDesign.space1),
            Expanded(
              child: Text(
                listing.place,
                style: context.textStyle(
                  FontSizeType.body1,
                  color: context.ds.textSecondary,
                ),
              ),
            ),
          ],
        ),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: AppDesign.space1),
          Text(
            meta.join('  •  '),
            style: context.textStyle(
              FontSizeType.body2,
              color: context.ds.textPrimary,
            ),
          ),
        ],
        const SizedBox(height: AppDesign.space3),
        Wrap(
          spacing: AppDesign.space2,
          runSpacing: AppDesign.space2,
          children: [
            if (listing.isPopular)
              AppBadge(
                label: 'immo.detail.popular'.tr,
                tone: AppBadgeTone.accent,
                icon: Icons.favorite_border_rounded,
              ),
            if (listing.isFeatured)
              AppBadge(
                label: 'immo.card.featured'.tr,
                tone: AppBadgeTone.accent,
                icon: Icons.star_rounded,
              ),
            if (listing.owner?.isVerified ?? false)
              AppBadge(
                label: 'immo.detail.verified_owner'.tr,
                tone: AppBadgeTone.success,
                icon: Icons.verified_rounded,
              ),
            if (listing.isLand)
              AppBadge(
                label: listing.landTitled
                    ? 'immo.land.titled'.tr
                    : 'immo.land.not_titled'.tr,
                tone: listing.landTitled
                    ? AppBadgeTone.success
                    : AppBadgeTone.warning,
                icon: Icons.description_outlined,
              ),
            if (listing.isLand && listing.subdivision != null)
              ImmoSaleModeBadge(listing: listing),
            if (listing.isLand && listing.serviced)
              AppBadge(
                label: 'immo.land.serviced'.tr,
                tone: AppBadgeTone.success,
                icon: Icons.bolt_rounded,
              ),
            if (listing.unitsAvailable <= 0)
              AppBadge(
                label: listing.isLand
                    ? 'immo.card.unavailable'.tr
                    : 'immo.card.reserved'.tr,
                tone: AppBadgeTone.danger,
                icon: Icons.event_busy_outlined,
              ),
            if (listing.lowStock)
              AppBadge(
                label: 'immo.card.places_left'.trParams({
                  'count': '${listing.unitsAvailable}',
                }),
                tone: AppBadgeTone.danger,
                icon: Icons.error_outline_rounded,
              ),
          ],
        ),
      ],
    );
  }
}

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppDesign.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt_rounded, color: AppDesign.info),
              const SizedBox(width: AppDesign.space1),
              Text(
                'immo.detail.offer'.tr,
                style: context.textStyle(
                  FontSizeType.subtitle1,
                  fontWeight: FontWeight.w700,
                  color: AppDesign.info,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDesign.space2),
          Text(
            text,
            style: context.textStyle(
              FontSizeType.body1,
              color: context.ds.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _HighlightTile extends StatelessWidget {
  const _HighlightTile({required this.amenity});

  final RealEstateAmenity amenity;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.space3),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppDesign.accent,
              borderRadius: BorderRadius.circular(AppDesign.radiusSm),
            ),
            child: Icon(
              immoAmenityIcon(amenity.icon),
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: AppDesign.space3),
          Expanded(
            child: Text(
              amenity.name,
              style: context.textStyle(
                FontSizeType.body1,
                color: context.ds.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Description extends StatelessWidget {
  const _Description({
    required this.text,
    required this.expanded,
    required this.onToggle,
  });

  final String text;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final long = text.length > 220;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          maxLines: expanded || !long ? null : 4,
          overflow: expanded || !long ? null : TextOverflow.ellipsis,
          style: context.textStyle(
            FontSizeType.body1,
            color: context.ds.textPrimary,
            height: 1.5,
          ),
        ),
        if (long)
          TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              foregroundColor: AppDesign.accent,
            ),
            onPressed: onToggle,
            child: Text(
              expanded ? 'immo.detail.see_less'.tr : 'immo.detail.see_more'.tr,
            ),
          ),
      ],
    );
  }
}

/// Accès et quartier : le questionnaire du bailleur, en clair.
class _AccessList extends StatelessWidget {
  const _AccessList({required this.listing});

  final RealEstateListing listing;

  @override
  Widget build(BuildContext context) {
    final a = listing.access;
    final rows = <(IconData, String)>[
      if (a.roadAccess == 'roadside')
        (Icons.add_road_rounded, 'immo.access.roadside'.tr)
      else if (a.distanceToRoadM != null)
        (
          Icons.add_road_rounded,
          'immo.access.distance'.trParams({'meters': '${a.distanceToRoadM}'}),
        ),
      if (a.roadCondition != null)
        (Icons.route_outlined, 'immo.access.road_${a.roadCondition}'.tr),
      (
        Icons.terrain_outlined,
        a.isLandlocked
            ? 'immo.access.landlocked'.tr
            : 'immo.access.not_landlocked'.tr,
      ),
      if (a.waterSource != null)
        (Icons.water_drop_outlined, 'immo.access.water_${a.waterSource}'.tr),
      if (a.electricity != null)
        (Icons.bolt_rounded, 'immo.access.electricity_${a.electricity}'.tr),
      if (a.securityLevel != null)
        (Icons.shield_outlined, 'immo.access.security_${a.securityLevel}'.tr),
      if (a.hasParking) (Icons.local_parking_rounded, 'immo.access.parking'.tr),
      if (a.hasFence) (Icons.fence_rounded, 'immo.access.fence'.tr),
      if (a.hasGuard) (Icons.security_rounded, 'immo.access.guard'.tr),
      if (listing.isRent && listing.minLeaseMonths != null)
        (
          Icons.event_repeat_rounded,
          'immo.access.min_lease'.trParams({
            'months': '${listing.minLeaseMonths}',
          }),
        ),
      if (listing.isRent && listing.advanceMonths != null)
        (
          Icons.payments_outlined,
          'immo.access.advance'.trParams({
            'months': '${listing.advanceMonths}',
          }),
        ),
      if (listing.isLand && listing.landTitleStatus != null)
        (Icons.description_outlined, listing.landTitleStatus!),
    ];

    return Column(
      children: [
        for (final (icon, text) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDesign.space3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: context.ds.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppDesign.radiusSm),
                  ),
                  child: Icon(icon, size: 20, color: context.ds.textPrimary),
                ),
                const SizedBox(width: AppDesign.space3),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: AppDesign.space2),
                    child: Text(
                      text,
                      style: context.textStyle(
                        FontSizeType.body1,
                        color: context.ds.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AmenityGroup extends StatelessWidget {
  const _AmenityGroup({required this.title, required this.items});

  final String title;
  final List<RealEstateAmenity> items;

  Widget _tile(BuildContext context, RealEstateAmenity a) => Padding(
    padding: const EdgeInsets.only(bottom: AppDesign.space3),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: context.ds.surfaceMuted,
            borderRadius: BorderRadius.circular(AppDesign.radiusSm),
          ),
          child: Icon(
            immoAmenityIcon(a.icon),
            color: context.ds.textPrimary,
            size: 22,
          ),
        ),
        const SizedBox(width: AppDesign.space3),
        Expanded(
          child: Text(
            a.name,
            style: context.textStyle(
              FontSizeType.body1,
              color: context.ds.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('$title (${items.length})'),
        for (final a in items.take(4)) _tile(context, a),
        if (items.length > 4)
          AppButton(
            label: 'immo.detail.see_all'.trParams({
              'count': '${items.length}',
              'what': title.toLowerCase(),
            }),
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.small,
            expand: false,
            onPressed: () => AppSheet.show(
              AppSheet(
                title: '$title (${items.length})',
                child: Column(
                  children: [for (final a in items) _tile(context, a)],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Location extends StatelessWidget {
  const _Location({required this.listing});

  final RealEstateListing listing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: context.ds.surfaceMuted,
            borderRadius: BorderRadius.circular(AppDesign.radiusSm),
          ),
          child: Icon(
            Icons.location_on_outlined,
            color: context.ds.textPrimary,
          ),
        ),
        const SizedBox(width: AppDesign.space3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                listing.place,
                style: context.textStyle(
                  FontSizeType.body1,
                  fontWeight: FontWeight.w600,
                  color: context.ds.textPrimary,
                ),
              ),
              const SizedBox(height: AppDesign.space1),
              Text(
                listing.unlocked && listing.address != null
                    ? listing.address!
                    : 'immo.detail.address_hidden'.tr,
                style: context.textStyle(
                  FontSizeType.body2,
                  color: context.ds.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UnitCard extends StatelessWidget {
  const _UnitCard({
    required this.listing,
    required this.unit,
    required this.selected,
    required this.onSelect,
    required this.onReserve,
    required this.onContact,
    this.quantity = 1,
    this.onQuantity,
  });

  final RealEstateListing listing;
  final RealEstateUnit unit;
  final bool selected;

  /// Terrain : nombre de morceaux de ce lot (compteur si [onQuantity]).
  final int quantity;
  final ValueChanged<int>? onQuantity;
  final VoidCallback? onSelect;
  final VoidCallback? onReserve;
  final VoidCallback onContact;

  @override
  Widget build(BuildContext context) {
    final surface = unit.surfaceMin == null
        ? null
        : (unit.surfaceMax == null || unit.surfaceMax == unit.surfaceMin
              ? '${unit.surfaceMin} m²'
              : '${unit.surfaceMin} - ${unit.surfaceMax} m²');
    final features = <(IconData, String)>[
      if (!listing.isLand)
        (
          Icons.weekend_outlined,
          unit.furnished
              ? 'immo.card.furnished'.tr
              : 'immo.card.unfurnished'.tr,
        ),
      if (unit.capacity != null)
        (
          Icons.person_outline_rounded,
          'immo.detail.capacity'.trParams({'count': '${unit.capacity}'}),
        ),
      if (unit.kitchen != null)
        (Icons.kitchen_outlined, 'immo.detail.kitchen_${unit.kitchen}'.tr),
      if (listing.isLand && unit.serviced)
        (Icons.bolt_rounded, 'immo.land.serviced'.tr),
    ];
    final threshold =
        !listing.isLand &&
        unit.unitsTotal > 1 &&
        unit.unitsAvailable > 0 &&
        unit.unitsAvailable <= 4;
    final sold = !unit.isAvailable;
    // Terrain : prix au m² en grand, prix du morceau en dessous.
    final landPrice = listing.isLand
        ? ImmoLandPrice.of(listing, unit: unit)
        : null;

    final card = AppCard(
      onTap: onSelect,
      color: selected && !sold ? AppDesign.accentSubtle : null,
      padding: const EdgeInsets.all(AppDesign.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSelectionDot(isSelected: selected && !sold),
              const SizedBox(width: AppDesign.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      unit.label,
                      style: context.textStyle(
                        FontSizeType.subtitle1,
                        fontWeight: FontWeight.w700,
                        color: context.ds.textPrimary,
                      ),
                    ),
                    if (surface != null && surface != unit.label)
                      Text(
                        surface,
                        style: context.textStyle(
                          FontSizeType.body2,
                          color: context.ds.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (landPrice != null)
                Flexible(
                  child: ImmoLandPriceText(
                    price: landPrice,
                    end: true,
                    color: AppDesign.accent,
                    showFrom: false,
                  ),
                )
              else
                Obx(
                  () => Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        immoOfferPrice(listing, unit: unit),
                        style: context.textStyle(
                          FontSizeType.subtitle1,
                          fontWeight: FontWeight.w800,
                          color: AppDesign.accent,
                        ),
                      ),
                      if (immoHasDiscount(listing, unit: unit))
                        Text(
                          immoOfferPrice(listing, unit: unit, old: true),
                          style: context
                              .textStyle(
                                FontSizeType.caption,
                                color: context.ds.textTertiary,
                              )
                              .copyWith(decoration: TextDecoration.lineThrough),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          if (features.isNotEmpty) ...[
            const SizedBox(height: AppDesign.space3),
            Wrap(
              spacing: AppDesign.space4,
              runSpacing: AppDesign.space2,
              children: [
                for (final (icon, text) in features)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 18, color: context.ds.textSecondary),
                      const SizedBox(width: AppDesign.space1),
                      Text(
                        text,
                        style: context.textStyle(
                          FontSizeType.body2,
                          color: context.ds.textPrimary,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
          const Divider(height: AppDesign.space6),
          if (sold)
            Text(
              listing.isLand
                  ? 'immo.land.lot_sold'.tr
                  : 'immo.card.reserved'.tr,
              style: context.textStyle(
                FontSizeType.body2,
                fontWeight: FontWeight.w700,
                color: AppDesign.danger,
              ),
            )
          else ...[
            if (threshold)
              Padding(
                padding: const EdgeInsets.only(bottom: AppDesign.space1),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_rounded,
                      size: 18,
                      color: AppDesign.danger,
                    ),
                    const SizedBox(width: AppDesign.space1),
                    Text(
                      'immo.detail.last_places'.trParams({
                        'count': '${unit.unitsAvailable}',
                      }),
                      style: context.textStyle(
                        FontSizeType.body2,
                        fontWeight: FontWeight.w700,
                        color: AppDesign.danger,
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppDesign.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: AppDesign.space2),
                Text(
                  listing.isLand && unit.unitsTotal > 1
                      ? 'immo.land.lots_available'.trParams({
                          'count': '${unit.unitsAvailable}',
                        })
                      : unit.availableFrom == null ||
                            !unit.availableFrom!.isAfter(DateTime.now())
                      ? (listing.isLand
                            ? 'immo.card.land_available'.tr
                            : 'immo.card.available_now'.tr)
                      : 'immo.card.available_from'.trParams({
                          'date': immoDate(unit.availableFrom!),
                        }),
                  style: context.textStyle(
                    FontSizeType.body2,
                    color: context.ds.textPrimary,
                  ),
                ),
              ],
            ),
          ],
          if (listing.isLand && selected && !sold && onQuantity != null) ...[
            const SizedBox(height: AppDesign.space3),
            ImmoQuantityInput(
              key: ValueKey('lot-quantity-${unit.id}'),
              label: 'immo.lots.quantity'.tr,
              unitLabel: 'immo.lots.quantity_unit'.tr,
              value: quantity,
              min: 1,
              max: unit.unitsAvailable,
              onChanged: onQuantity!,
            ),
          ],
          if (listing.isLand && selected && !sold && unit.payment != null) ...[
            const SizedBox(height: AppDesign.space3),
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppDesign.space3,
                AppDesign.space3,
                AppDesign.space3,
                AppDesign.space1,
              ),
              decoration: BoxDecoration(
                color: context.ds.surface,
                borderRadius: BorderRadius.circular(AppDesign.radiusSm),
                border: Border.all(color: context.ds.border),
              ),
              child: ImmoLotPaymentDetails(
                payment: immoLotPaymentTimes(unit.payment!, quantity),
                showLotPrice: quantity > 1,
                lotCount: quantity,
              ),
            ),
          ],
          const SizedBox(height: AppDesign.space3),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'immo.detail.contact_short'.tr,
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.small,
                  onPressed: onContact,
                ),
              ),
              const SizedBox(width: AppDesign.space3),
              Expanded(
                child: AppButton(
                  label: listing.isSale
                      ? 'immo.detail.contact'.tr
                      : listing.isLand
                      ? 'immo.detail.pay_deposit'.tr
                      : 'immo.detail.reserve'.tr,
                  size: AppButtonSize.small,
                  onPressed: onReserve,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    // Morceau vendu : grisé, non sélectionnable.
    return sold ? Opacity(opacity: 0.5, child: card) : card;
  }
}

/// « Tout le terrain » : tous les morceaux encore en vente, en un seul paiement.
class _WholeLandCard extends StatelessWidget {
  const _WholeLandCard({
    required this.subdivision,
    required this.onReserve,
    required this.onContact,
  });

  final RealEstateSubdivision subdivision;
  final VoidCallback? onReserve;
  final VoidCallback onContact;

  @override
  Widget build(BuildContext context) {
    final count = subdivision.lotsAvailable;

    return AppCard(
      color: AppDesign.accentSubtle,
      padding: const EdgeInsets.all(AppDesign.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppSelectionDot(isSelected: true),
              const SizedBox(width: AppDesign.space3),
              Expanded(
                child: Text(
                  'immo.lots.whole_label'.trParams({'count': '$count'}),
                  style: context.textStyle(
                    FontSizeType.subtitle1,
                    fontWeight: FontWeight.w800,
                    color: context.ds.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDesign.space3),
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppDesign.space3,
              AppDesign.space3,
              AppDesign.space3,
              AppDesign.space1,
            ),
            decoration: BoxDecoration(
              color: context.ds.surface,
              borderRadius: BorderRadius.circular(AppDesign.radiusSm),
              border: Border.all(color: context.ds.border),
            ),
            child: ImmoLotPaymentDetails(
              payment: subdivision.wholePayment!,
              lotCount: count,
            ),
          ),
          const SizedBox(height: AppDesign.space3),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'immo.detail.contact_short'.tr,
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.small,
                  onPressed: onContact,
                ),
              ),
              const SizedBox(width: AppDesign.space3),
              Expanded(
                child: AppButton(
                  label: 'immo.detail.pay_deposit'.tr,
                  size: AppButtonSize.small,
                  onPressed: onReserve,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Protection ASSO, en accordéon (capture « Protection des locataires »).
class _Protection extends StatelessWidget {
  const _Protection({required this.listing});

  final RealEstateListing listing;

  @override
  Widget build(BuildContext context) {
    final days = '${listing.visitWindowDays}';
    final items = <(IconData, String, String)>[
      if (listing.isLand)
        (
          Icons.account_balance_outlined,
          'immo.protection.partner_title'.tr,
          'immo.protection.partner_body'.tr,
        )
      else
        (
          Icons.badge_outlined,
          'immo.protection.verified_title'.tr,
          'immo.protection.verified_body'.tr,
        ),
      (
        Icons.verified_user_outlined,
        'immo.protection.payment_title'.tr,
        (listing.isLand
                ? 'immo.protection.payment_body_land'
                : 'immo.protection.payment_body')
            .trParams({'days': days}),
      ),
      (
        Icons.gavel_rounded,
        'immo.protection.dispute_title'.tr,
        'immo.protection.dispute_body'.tr,
      ),
      (
        Icons.info_outline_rounded,
        'immo.protection.fees_title'.tr,
        'immo.protection.fees_body'.tr,
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDesign.space2,
        vertical: AppDesign.space3,
      ),
      decoration: BoxDecoration(
        color: AppDesign.accentSubtle,
        borderRadius: BorderRadius.circular(AppDesign.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppDesign.space2),
            child: Text(
              listing.isLand
                  ? 'immo.protection.title_land'.tr
                  : 'immo.protection.title'.tr,
              style: context.textStyle(
                FontSizeType.subtitle1,
                fontWeight: FontWeight.w800,
                color: AppDesign.accentText,
              ),
            ),
          ),
          for (final (icon, title, body) in items)
            Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(
                  horizontal: AppDesign.space2,
                ),
                childrenPadding: const EdgeInsets.fromLTRB(
                  48,
                  0,
                  AppDesign.space2,
                  AppDesign.space2,
                ),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                leading: Icon(icon, color: AppDesign.accentText),
                iconColor: AppDesign.accentText,
                collapsedIconColor: AppDesign.accentText,
                title: Text(
                  title,
                  style: context.textStyle(
                    FontSizeType.body1,
                    fontWeight: FontWeight.w600,
                    color: AppDesign.neutral900,
                  ),
                ),
                children: [
                  Text(
                    body,
                    style: context.textStyle(
                      FontSizeType.body2,
                      color: AppDesign.neutral800,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Carte du bailleur : vérifié, masqué avant paiement.
class _OwnerCard extends StatelessWidget {
  const _OwnerCard({required this.listing, required this.onContact});

  final RealEstateListing listing;
  final VoidCallback onContact;

  @override
  Widget build(BuildContext context) {
    final owner = listing.owner;
    final contactUnlocked =
        listing.unlocked &&
        !listing.isOwnListing &&
        (owner?.name?.isNotEmpty ?? false) &&
        (owner?.phone?.isNotEmpty ?? false);
    final name = contactUnlocked ? owner!.name! : 'immo.owner.hidden_name'.tr;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppDesign.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: AppDesign.accentSubtle,
                          child: const Icon(
                            Icons.person_rounded,
                            color: AppDesign.accent,
                            size: 30,
                          ),
                        ),
                        if (owner?.isVerified ?? false)
                          const Positioned(
                            right: -2,
                            bottom: -2,
                            child: CircleAvatar(
                              radius: 10,
                              backgroundColor: Colors.white,
                              child: Icon(
                                Icons.verified_rounded,
                                size: 18,
                                color: AppDesign.success,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: AppDesign.space3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: context.textStyle(
                              FontSizeType.subtitle1,
                              fontWeight: FontWeight.w700,
                              color: context.ds.textPrimary,
                            ),
                          ),
                          if (owner?.memberSince != null)
                            Text(
                              'immo.owner.member_since'.trParams({
                                'year': '${owner!.memberSince}',
                              }),
                              style: context.textStyle(
                                FontSizeType.body2,
                                color: context.ds.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppDesign.space3),
                if (owner?.isVerified ?? false)
                  _bullet(context, 'immo.owner.identity_verified'.tr),
                _bullet(context, 'immo.owner.charter'.tr),
                const SizedBox(height: AppDesign.space2),
                if (contactUnlocked)
                  Row(
                    children: [
                      const Icon(
                        Icons.phone_outlined,
                        size: 18,
                        color: AppDesign.success,
                      ),
                      const SizedBox(width: AppDesign.space2),
                      Text(
                        owner!.phone!,
                        style: context.textStyle(
                          FontSizeType.body1,
                          fontWeight: FontWeight.w700,
                          color: context.ds.textPrimary,
                        ),
                      ),
                    ],
                  )
                else
                  Text(
                    'immo.owner.hidden_help'.tr,
                    style: context.textStyle(
                      FontSizeType.body2,
                      color: context.ds.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppDesign.space3),
            decoration: BoxDecoration(
              color: context.ds.surfaceMuted,
              border: Border(top: BorderSide(color: context.ds.border)),
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: AppButton(
                label: 'immo.detail.contact'.tr,
                variant: AppButtonVariant.secondary,
                expand: false,
                icon: Icons.chat_bubble_outline_rounded,
                onPressed: onContact,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bullet(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: AppDesign.space1),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 7),
          child: Icon(Icons.circle, size: 6, color: AppDesign.accent),
        ),
        const SizedBox(width: AppDesign.space2),
        Expanded(
          child: Text(
            text,
            style: context.textStyle(
              FontSizeType.body1,
              color: context.ds.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Barre fixe : prix, « Contacter ASSO », « Réserver ».
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.listing,
    required this.unit,
    required this.onContact,
    required this.onReserve,
    this.choice = ImmoLotChoice.single,
  });

  final RealEstateListing listing;
  final RealEstateUnit? unit;
  final ImmoLotChoice choice;
  final VoidCallback onContact;
  final VoidCallback onReserve;

  /// Plusieurs morceaux : « Parcelle × 3 » puis le prix total.
  Widget? _selectionPrice(BuildContext context) {
    final sub = listing.subdivision;
    final total = choice.whole
        ? sub?.wholePayment?.lotPrice
        : (unit == null ? null : unit!.price * choice.quantity);
    if (!choice.isMultiple || total == null) return null;

    return Obx(
      () => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            choice.label(unit, lots: sub?.lotsAvailable),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textStyle(
              FontSizeType.caption,
              color: context.ds.textSecondary,
            ),
          ),
          Text(
            immoPrice(total),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textStyle(
              FontSizeType.subtitle1,
              fontWeight: FontWeight.w800,
              color: context.ds.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final available = choice.whole
        ? (listing.subdivision?.canBuyWhole ?? false)
        : unit?.isAvailable ?? listing.unitsAvailable > 0;
    final selectionPrice = _selectionPrice(context);

    return Container(
      padding: EdgeInsets.fromLTRB(
        context.ds.gutter,
        AppDesign.space3,
        context.ds.gutter,
        AppDesign.space3,
      ),
      decoration: BoxDecoration(
        color: context.ds.surface,
        border: Border(top: BorderSide(color: context.ds.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: selectionPrice != null
                ? selectionPrice
                : listing.isLand
                ? ImmoLandPriceText(
                    price: ImmoLandPrice.of(listing, unit: unit),
                    lotSurface: unit == null && listing.subdivision != null
                        ? immoLotSurface(listing.subdivision!)
                        : null,
                    showFrom: unit == null,
                  )
                : Obx(
                    () => Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (unit == null && listing.priceFrom)
                          Text(
                            'immo.card.from'.tr,
                            style: context.textStyle(
                              FontSizeType.caption,
                              color: context.ds.textSecondary,
                            ),
                          ),
                        Text(
                          immoOfferPrice(listing, unit: unit),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textStyle(
                            FontSizeType.subtitle1,
                            fontWeight: FontWeight.w800,
                            color: context.ds.textPrimary,
                          ),
                        ),
                        if (immoHasDiscount(listing, unit: unit))
                          Text(
                            immoOfferPrice(listing, unit: unit, old: true),
                            style: context
                                .textStyle(
                                  FontSizeType.caption,
                                  color: context.ds.textTertiary,
                                )
                                .copyWith(
                                  decoration: TextDecoration.lineThrough,
                                ),
                          ),
                      ],
                    ),
                  ),
          ),
          IconButton.outlined(
            tooltip: 'immo.detail.contact'.tr,
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            onPressed: onContact,
          ),
          const SizedBox(width: AppDesign.space2),
          AppButton(
            label: listing.isSale
                ? 'immo.detail.contact'.tr
                : listing.isLand
                ? 'immo.detail.pay_deposit'.tr
                : available
                ? 'immo.detail.reserve'.tr
                : 'immo.detail.already_reserved'.tr,
            expand: false,
            onPressed: available && !listing.isOwnListing
                ? (listing.isSale ? onContact : onReserve)
                : null,
          ),
        ],
      ),
    );
  }
}
