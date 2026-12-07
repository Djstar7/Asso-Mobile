import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../data/models/promo_banner.dart';
import '../../data/services/promo_service.dart';
import '../utils/app_design.dart';
import '../utils/app_theme_system.dart';
import 'app_network_image.dart';

/// Visuel d'une publicité : l'affiche, ou la vidéo lue sans le son dès
/// qu'elle est à l'écran, avec un bouton pour activer le son.
///
/// La vue est comptée une fois par session quand la pub est vraiment vue
/// (moitié visible). [onEnded] signale la fin d'une vidéo non bouclée : le
/// carrousel passe alors à la pub suivante.
class PromoMedia extends StatefulWidget {
  const PromoMedia({
    super.key,
    required this.banner,
    this.active = true,
    this.loop = true,
    this.onEnded,
  });

  final PromoBanner banner;

  /// Page affichée du carrousel : hors de cette page, la vidéo se met en pause.
  final bool active;
  final bool loop;
  final VoidCallback? onEnded;

  @override
  State<PromoMedia> createState() => _PromoMediaState();
}

class _PromoMediaState extends State<PromoMedia> {
  VideoPlayerController? _controller;
  Future<void>? _initializing;
  bool _visible = false;
  bool _muted = true;
  bool _failed = false;
  bool _endNotified = false;

  bool get _shouldPlay => widget.active && _visible;

  @override
  void didUpdateWidget(covariant PromoMedia oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.banner.videoUrl != widget.banner.videoUrl) {
      _disposeController();
      _failed = false;
    }
    if (oldWidget.active != widget.active) {
      // Revenir sur la diapo relance la vidéo depuis le début.
      if (widget.active) _endNotified = false;
      _sync(restart: widget.active);
    }
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  void _disposeController() {
    final controller = _controller;
    _controller = null;
    _initializing = null;
    controller?.removeListener(_onTick);
    controller?.dispose();
  }

  Future<void> _ensureController() {
    return _initializing ??= () async {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.banner.videoUrl!),
        // Muette par défaut : ne coupe pas la musique de l'utilisateur.
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      _controller = controller;
      try {
        await controller.initialize();
        await controller.setLooping(widget.loop);
        await controller.setVolume(_muted ? 0 : 1);
      } catch (e) {
        debugPrint('[PromoMedia] lecture impossible : $e');
        if (identical(_controller, controller)) {
          _controller = null;
          controller.dispose();
          // L'affiche reste : une vidéo illisible ne casse pas la pub.
          if (mounted) setState(() => _failed = true);
          widget.onEnded?.call();
        }
        return;
      }
      controller.addListener(_onTick);
      if (mounted) setState(() {});
    }();
  }

  void _onTick() {
    final value = _controller?.value;
    if (value == null || widget.loop || _endNotified) return;
    if (value.isInitialized &&
        value.duration > Duration.zero &&
        value.position >= value.duration) {
      _endNotified = true;
      widget.onEnded?.call();
    }
  }

  Future<void> _sync({bool restart = false}) async {
    if (!widget.banner.isVideo || _failed) return;
    if (_shouldPlay) {
      await _ensureController();
      final controller = _controller;
      if (controller == null || !_shouldPlay) return;
      if (restart) await controller.seekTo(Duration.zero);
      await controller.play();
    } else {
      await _controller?.pause();
    }
  }

  Future<void> _toggleSound() async {
    setState(() => _muted = !_muted);
    await _controller?.setVolume(_muted ? 0 : 1);
  }

  @override
  Widget build(BuildContext context) {
    final banner = widget.banner;
    final width = MediaQuery.sizeOf(context).width;
    final poster = banner.imageUrl != null
        ? AppNetworkImage(
            url: banner.imageUrl!,
            decodeSize: Size(width, width * 9 / 16),
          )
        : ColoredBox(color: context.ds.surfaceMuted);

    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;

    return VisibilityDetector(
      key: ObjectKey(this),
      onVisibilityChanged: (info) {
        if (!mounted) return;
        if (info.visibleFraction >= 0.5 && widget.active) {
          PromoService.trackImpression(banner);
        }
        final visible = info.visibleFraction >= 0.4;
        if (visible == _visible) return;
        _visible = visible;
        _sync();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          poster,
          if (ready)
            FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: controller.value.size.width,
                height: controller.value.size.height,
                child: VideoPlayer(controller),
              ),
            ),
          if (ready)
            Positioned(
              right: AppDesign.space3,
              top: AppDesign.space3,
              child: Material(
                color: Colors.black.withValues(alpha: 0.55),
                shape: const CircleBorder(),
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: _muted
                      ? 'core.video.unmute'.tr
                      : 'core.video.mute'.tr,
                  onPressed: _toggleSound,
                  icon: Icon(
                    _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Mention « Publicité » : la pub ressemble à du contenu, la mention évite la
/// confusion.
class PromoChip extends StatelessWidget {
  const PromoChip({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AppDesign.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.campaign_rounded, size: 12, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            'promo.sponsored'.tr,
            style: context.textStyle(
              FontSizeType.overline,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bouton blanc « Découvrir » (ou le texte choisi par l'admin).
class PromoCta extends StatelessWidget {
  const PromoCta({super.key, required this.banner, this.filled = false});

  final PromoBanner banner;

  /// Couleur de la marque (sur fond clair) plutôt que blanc (sur visuel).
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : AppDesign.neutral900;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDesign.space4,
        vertical: AppDesign.space2 + 2,
      ),
      decoration: BoxDecoration(
        color: filled ? AppDesign.accent : Colors.white,
        borderRadius: BorderRadius.circular(AppDesign.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              banner.ctaLabel ?? banner.defaultCtaKey.tr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.textStyle(
                FontSizeType.caption,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
          const SizedBox(width: AppDesign.space1),
          Icon(Icons.arrow_forward_rounded, size: 15, color: fg),
        ],
      ),
    );
  }
}

/// Carrousel de publicités plein largeur, en 16/9 : titre et bouton sur le
/// visuel. Une vidéo va au bout avant de passer à la suivante ; une affiche
/// reste [imageDuration]. Le défilement s'arrête tant que la souris est sur
/// la pub ou que le doigt reste appuyé, et reprend ensuite.
class PromoCarousel extends StatefulWidget {
  const PromoCarousel({
    super.key,
    required this.banners,
    this.imageDuration = const Duration(seconds: 5),
  });

  final List<PromoBanner> banners;
  final Duration imageDuration;

  @override
  State<PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<PromoCarousel> {
  final PageController _pages = PageController();
  Timer? _timer;
  int _index = 0;

  // Pause : souris sur la pub (web, ordinateur) ou doigt appuyé.
  bool _hovered = false;
  int _pointersDown = 0;
  // Vidéo terminée pendant la pause : on passe à la suite à la reprise.
  bool _endedWhilePaused = false;

  bool get _paused => _hovered || _pointersDown > 0;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(covariant PromoCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.banners.length) _index = 0;
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    if (widget.banners.length < 2 || _paused) return;
    // Une vidéo décide elle-même de la suite (onEnded).
    if (widget.banners[_index].isVideo) return;
    _timer = Timer(widget.imageDuration, _next);
  }

  void _setPause({bool? hovered, int pointerDelta = 0}) {
    final wasPaused = _paused;
    if (hovered != null) _hovered = hovered;
    _pointersDown = (_pointersDown + pointerDelta).clamp(0, 10);
    if (_paused == wasPaused) return;
    if (_paused) {
      _timer?.cancel();
    } else if (_endedWhilePaused) {
      _endedWhilePaused = false;
      _next();
    } else {
      // L'affiche repart pour une durée pleine : on a le temps de la relire.
      _schedule();
    }
  }

  void _onVideoEnded() {
    if (_paused) {
      _endedWhilePaused = true;
    } else {
      _next();
    }
  }

  void _next() {
    if (!mounted || !_pages.hasClients || widget.banners.length < 2) return;
    final next = (_index + 1) % widget.banners.length;
    _pages.animateToPage(
      next,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    if (banners.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        MouseRegion(
          onEnter: (_) => _setPause(hovered: true),
          onExit: (_) => _setPause(hovered: false),
          child: Listener(
            onPointerDown: (_) => _setPause(pointerDelta: 1),
            onPointerUp: (_) => _setPause(pointerDelta: -1),
            onPointerCancel: (_) => _setPause(pointerDelta: -1),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: PageView.builder(
                controller: _pages,
                itemCount: banners.length,
                onPageChanged: (i) {
                  _endedWhilePaused = false;
                  setState(() => _index = i);
                  _schedule();
                },
                itemBuilder: (context, i) => PromoSlide(
                  banner: banners[i],
                  active: i == _index,
                  loop: banners.length < 2,
                  onEnded: _onVideoEnded,
                ),
              ),
            ),
          ),
        ),
        if (banners.length > 1) ...[
          const SizedBox(height: AppDesign.space2),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < banners.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _index ? AppDesign.accent : context.ds.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Une diapo : visuel, voile, titre, texte et bouton.
class PromoSlide extends StatelessWidget {
  const PromoSlide({
    super.key,
    required this.banner,
    this.active = true,
    this.loop = true,
    this.onEnded,
  });

  final PromoBanner banner;
  final bool active;
  final bool loop;
  final VoidCallback? onEnded;

  @override
  Widget build(BuildContext context) {
    final hasText = banner.title != null || banner.subtitle != null;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.ds.gutter),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppDesign.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: banner.hasTarget ? () => PromoService.open(banner) : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PromoMedia(
                banner: banner,
                active: active,
                loop: loop,
                onEnded: onEnded,
              ),
              if (hasText || banner.hasTarget)
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          AppDesign.neutral900.withValues(alpha: 0.75),
                        ],
                        stops: const [0.45, 1.0],
                      ),
                    ),
                  ),
                ),
              const Positioned(
                top: AppDesign.space3,
                left: AppDesign.space3,
                child: PromoChip(),
              ),
              Positioned(
                left: AppDesign.space4,
                right: AppDesign.space4,
                bottom: AppDesign.space4,
                child: IgnorePointer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (banner.title != null)
                        Text(
                          banner.title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textStyle(
                            FontSizeType.h4,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      if (banner.subtitle != null) ...[
                        const SizedBox(height: AppDesign.space1),
                        Text(
                          banner.subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.textStyle(
                            FontSizeType.caption,
                            color: Colors.white.withValues(alpha: 0.92),
                            height: 1.4,
                          ),
                        ),
                      ],
                      if (banner.hasTarget) ...[
                        const SizedBox(height: AppDesign.space3),
                        PromoCta(banner: banner),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bandeau publicitaire intercalé dans une liste (accueil, Immobilier) :
/// visuel 16/9 puis titre, texte et bouton.
class PromoFeedCard extends StatelessWidget {
  const PromoFeedCard({super.key, required this.banner, this.padding});

  final PromoBanner banner;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final ds = context.ds;
    final radius = BorderRadius.circular(AppDesign.radiusLg);
    final hasText = banner.title != null || banner.subtitle != null;

    return Padding(
      padding:
          padding ??
          EdgeInsets.symmetric(
            horizontal: AppDesign.gutter(context),
            vertical: AppDesign.space3,
          ),
      child: Material(
        color: ds.surface,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: banner.hasTarget ? () => PromoService.open(banner) : null,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: ds.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PromoMedia(banner: banner),
                      const Positioned(
                        top: AppDesign.space3,
                        left: AppDesign.space3,
                        child: PromoChip(),
                      ),
                    ],
                  ),
                ),
                if (hasText || banner.hasTarget)
                  Padding(
                    padding: const EdgeInsets.all(AppDesign.space4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (banner.title != null)
                                Text(
                                  banner.title!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textStyle(
                                    FontSizeType.body1,
                                    fontWeight: FontWeight.w700,
                                    color: ds.textPrimary,
                                  ),
                                ),
                              if (banner.subtitle != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  banner.subtitle!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textStyle(
                                    FontSizeType.caption,
                                    color: ds.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (banner.hasTarget) ...[
                          const SizedBox(width: AppDesign.space3),
                          PromoCta(banner: banner, filled: true),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pop-up d'ouverture : affiche ou vidéo en grand, fermable, une fois par
/// jour et par publicité.
class PromoPopup extends StatelessWidget {
  const PromoPopup({super.key, required this.banner});

  final PromoBanner banner;

  static bool _open = false;

  /// Affiche la pop-up du jour s'il y en a une. Sans effet si une pop-up
  /// est déjà ouverte.
  static Future<void> showIfAny() async {
    if (_open) return;
    final banner = await PromoService.popupToShow();
    if (banner == null || Get.context == null || _open) return;
    _open = true;
    PromoService.markPopupSeen(banner.id);
    try {
      await Get.dialog<void>(
        PromoPopup(banner: banner),
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: 0.7),
      );
    } finally {
      _open = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // Affiche portrait (1080 × 1350) ou vidéo 16/9 : la vidéo garde son format.
    final ratio = banner.isVideo ? (banner.videoAspectRatio ?? 16 / 9) : 4 / 5;
    final maxWidth = size.width - AppDesign.space5 * 2;

    void openTarget() {
      Get.back<void>();
      PromoService.open(banner);
    }

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth.clamp(0, 480),
          maxHeight: size.height * 0.8,
        ),
        child: Material(
          color: context.ds.surface,
          borderRadius: BorderRadius.circular(AppDesign.radiusLg),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: AspectRatio(
                  aspectRatio: ratio,
                  child: GestureDetector(
                    onTap: banner.hasTarget ? openTarget : null,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PromoMedia(banner: banner),
                        const Positioned(
                          top: AppDesign.space3,
                          left: AppDesign.space3,
                          child: PromoChip(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppDesign.space4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (banner.title != null)
                      Text(
                        banner.title!,
                        style: context.textStyle(
                          FontSizeType.h4,
                          fontWeight: FontWeight.w700,
                          color: context.ds.textPrimary,
                        ),
                      ),
                    if (banner.subtitle != null) ...[
                      const SizedBox(height: AppDesign.space1),
                      Text(
                        banner.subtitle!,
                        style: context.textStyle(
                          FontSizeType.body2,
                          color: context.ds.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppDesign.space4),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Get.back<void>(),
                            child: Text('promo.close'.tr),
                          ),
                        ),
                        if (banner.hasTarget) ...[
                          const SizedBox(width: AppDesign.space3),
                          Expanded(
                            child: FilledButton(
                              onPressed: openTarget,
                              child: Text(
                                banner.ctaLabel ?? banner.defaultCtaKey.tr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
