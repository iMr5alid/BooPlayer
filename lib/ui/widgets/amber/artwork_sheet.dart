import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart';

import '../../../auth/repositories/user_repository.dart';
import '../../../booplayer/artwork_choices.dart';
import '../../../data/models/aggregated_item.dart';
import '../../../data/services/media_server_client_factory.dart';
import '../../../l10n/app_localizations.dart';
import '../offline_aware_image.dart';
import '../overlay_sheet.dart';
import 'amber_cards.dart';
import 'amber_surface.dart';

/// What [item]'s pictures are picked for: itself, or the show of an episode or
/// a season, which are drawn with the show's.
AggregatedItem? artworkSubject(AggregatedItem item) {
  if (const {'Movie', 'Series', 'BoxSet'}.contains(item.type)) return item;
  final showId = item.seriesId;
  if (!const {'Episode', 'Season'}.contains(item.type) ||
      showId == null ||
      showId.isEmpty) {
    return null;
  }
  return AggregatedItem(
    id: showId,
    serverId: item.serverId,
    rawData: {
      'Id': showId,
      'Name': item.serverSeriesName ?? '',
      'Type': 'Series',
      'ImageTags': {
        'Primary': ?item.seriesPrimaryImageTag,
        'Logo': ?item.seriesLogoImageTag,
      },
      'BackdropImageTags': item.parentBackdropImageTags,
    },
  );
}

/// What can have its pictures picked.
bool canPickArtwork(AggregatedItem item) =>
    artworkSubject(item) != null &&
    GetIt.instance<MediaServerClientFactory>()
            .clientForServerOrActive(item.serverId)
            .serverType ==
        ServerType.emby;

/// Every poster, background and logo the server's sources have for [item], to
/// pick from. A pick shows at once behind the sheet, and only on this device.
Future<void> showArtworkSheet(BuildContext context, AggregatedItem item) =>
    showFocusRestoringModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.88,
        child: ArtworkSheet(item: artworkSubject(item) ?? item),
      ),
    );

class ArtworkSheet extends StatefulWidget {
  final AggregatedItem item;

  const ArtworkSheet({super.key, required this.item});

  @override
  State<ArtworkSheet> createState() => _ArtworkSheetState();
}

class _ArtworkSheetState extends State<ArtworkSheet> {
  late final _client = GetIt.instance<MediaServerClientFactory>()
      .clientForServerOrActive(widget.item.serverId);

  late final List<ImageType> _types = [
    ImageType.primary,
    ImageType.backdrop,
    ImageType.logo,
  ];
  late ImageType _type = _types.first;

  /// Null for every source.
  String? _source;

  final _offers = <ImageType, List<ArtworkOffer>>{};

  /// The server has nowhere to look for pictures of this kind of title.
  bool _noSources = false;
  final _failed = <ImageType>{};
  bool _sharing = false;

  bool get _isAdmin =>
      GetIt.instance<UserRepository>().currentUser?.isAdministrator ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_offers.isEmpty && _failed.isEmpty) unawaited(_load(_type));
  }

  Future<void> _load(ImageType type) async {
    final language = Localizations.localeOf(context).languageCode;
    if (_failed.remove(type)) setState(() {});
    try {
      final response = await _client.adminItemsApi.getRemoteImages(
        widget.item.id,
        imageType: type,
        includeAllLanguages: true,
      );
      if (!mounted) return;
      setState(() {
        _offers[type] = ArtworkOffer.parse(response, type, language: language);
        _noSources = (response['Providers'] as List?)?.isEmpty ?? false;
      });
    } catch (error) {
      debugPrint('[Artwork] ${type.name} could not be listed: $error');
      if (mounted) setState(() => _failed.add(type));
    }
  }

  void _show(ImageType type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      _source = null;
    });
    if (_offers[type] == null) unawaited(_load(type));
  }

  void _pick(String? url) {
    HapticFeedback.selectionClick();
    unawaited(ArtworkChoices.instance.pick(widget.item.id, _type, url));
  }

  /// Puts the picked picture on the server, for everyone who uses it.
  Future<void> _share(String url) async {
    final l10n = AppLocalizations.of(context);
    final type = _type;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.artworkForEveryone),
        content: Text(l10n.artworkForEveryoneNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _sharing = true);
    var done = false;
    try {
      await _client.adminItemsApi.downloadRemoteImage(
        widget.item.id,
        imageType: type,
        imageUrl: url,
      );
      done = true;
    } catch (error) {
      debugPrint('[Artwork] ${type.name} could not be shared: $error');
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text(done ? l10n.artworkShared : l10n.artworkShareFailed),
      ),
    );
    if (mounted) setState(() => _sharing = false);
  }

  /// The server's own picture, whatever was picked over it.
  String? get _original {
    final item = widget.item;
    final api = _client.imageApi;
    return PictureChoice.withoutPicks(
      () => switch (_type) {
        ImageType.primary => amberPosterUrl(item, api),
        ImageType.logo => amberLogoUrl(item, api),
        _ => amberBackdropUrl(item, api),
      },
    );
  }

  String _typeLabel(ImageType type, AppLocalizations l10n) => switch (type) {
    ImageType.primary => l10n.artworkPoster,
    ImageType.logo => l10n.logo,
    _ => l10n.artworkBackdrop,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final on = AppColorScheme.onBackground;
    final offers = _offers[_type];
    final sources = {
      for (final offer in offers ?? const <ArtworkOffer>[])
        if (offer.source.isNotEmpty) offer.source,
    }.toList();
    return ListenableBuilder(
      listenable: ArtworkChoices.instance,
      builder: (context, _) {
        final picked = ArtworkChoices.instance.of(widget.item.id, _type);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: on.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 2, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.artworkChange,
                          style: text.titleLarge?.copyWith(
                            color: on,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          l10n.artworkOnlyHere,
                          style: text.bodySmall?.copyWith(
                            color: on.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isAdmin && picked != null)
                    TextButton(
                      onPressed: _sharing
                          ? null
                          : () => unawaited(_share(picked)),
                      child: Text(l10n.artworkForEveryone),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _Words(
              words: [for (final type in _types) _typeLabel(type, l10n)],
              selected: _types.indexOf(_type),
              style: text.titleMedium,
              onSelect: (index) => _show(_types[index]),
            ),
            if (sources.length > 1)
              _Words(
                words: [l10n.all, ...sources.map(_sourceName)],
                selected: _source == null ? 0 : sources.indexOf(_source!) + 1,
                style: text.bodyMedium,
                onSelect: (index) => setState(
                  () => _source = index == 0 ? null : sources[index - 1],
                ),
              ),
            const SizedBox(height: 6),
            if (offers != null && offers.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  _noSources ? l10n.artworkNoSources : l10n.artworkNoOthers,
                  style: text.bodyMedium?.copyWith(
                    color: on.withValues(alpha: 0.75),
                  ),
                ),
              ),
            Expanded(child: _grid(l10n, text, offers, picked)),
          ],
        );
      },
    );
  }

  Widget _grid(
    AppLocalizations l10n,
    TextTheme text,
    List<ArtworkOffer>? offers,
    String? picked,
  ) {
    if (_failed.contains(_type)) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.artworkLoadFailed, style: text.bodyMedium),
            TextButton(
              onPressed: () => unawaited(_load(_type)),
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }
    if (offers == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final shown = [
      for (final offer in offers)
        if (_source == null || offer.source == _source) offer,
    ];
    final original = _original;
    final (extent, ratio) = switch (_type) {
      ImageType.primary => (150.0, 2 / 3),
      ImageType.logo => (220.0, 2.0),
      _ => (280.0, 16 / 9),
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final width = constraints.maxWidth - 32;
        final columns = ((width + gap) / (extent + gap)).ceil().clamp(2, 8);
        final cell = (width - gap * (columns - 1)) / columns;
        final caption = MediaQuery.textScalerOf(context).scale(12) * 1.5 + 8;
        return GridView.builder(
          key: ValueKey((_type, _source)),
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          ),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: gap,
            mainAxisSpacing: 10,
            mainAxisExtent: cell / ratio + caption,
          ),
          itemCount: shown.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return _Offer(
                url: original,
                caption: l10n.artworkOriginal,
                aspectRatio: ratio,
                contain: _type == ImageType.logo,
                picked: picked == null,
                onTap: () => _pick(null),
              );
            }
            final offer = shown[index - 1];
            return _Offer(
              url: offer.thumbnail,
              caption: [
                _sourceName(offer.source),
                ?offer.language?.toUpperCase(),
              ].join(' · '),
              aspectRatio: ratio,
              contain: _type == ImageType.logo,
              picked: picked == offer.url,
              onTap: () => _pick(offer.url),
            );
          },
        );
      },
    );
  }

  /// The way each source writes its own name.
  static String _sourceName(String source) =>
      switch (source.toLowerCase().replaceAll(' ', '')) {
        'themoviedb' => 'TMDB',
        'fanart' || 'fanart.tv' => 'Fanart',
        'thetvdb' => 'TVDB',
        _ => source,
      };
}

/// Words side by side with a line under the picked one.
class _Words extends StatelessWidget {
  final List<String> words;
  final int selected;
  final TextStyle? style;
  final ValueChanged<int> onSelect;

  const _Words({
    required this.words,
    required this.selected,
    required this.style,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      children: [
        for (final (index, word) in words.indexed)
          Semantics(
            button: true,
            selected: index == selected,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onSelect(index),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                child: IntrinsicWidth(
                  child: Column(
                    children: [
                      Text(
                        word,
                        style: style?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColorScheme.onBackground.withValues(
                            alpha: index == selected ? 1 : 0.55,
                          ),
                        ),
                      ),
                      AmberUnderline(shown: index == selected),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// One picture. The picked one gets a gold edge and a tick that pops in.
class _Offer extends StatelessWidget {
  final String? url;
  final String caption;
  final double aspectRatio;
  final bool contain;
  final bool picked;
  final VoidCallback onTap;

  const _Offer({
    required this.url,
    required this.caption,
    required this.aspectRatio,
    required this.contain,
    required this.picked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final on = AppColorScheme.onBackground;
    final url = this.url;
    final blank = ColoredBox(
      color: AppColorScheme.surfaceVariant,
      child: Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: on.withValues(alpha: 0.3),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: picked,
      label: caption,
      excludeSemantics: true,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: aspectRatio,
            child: AnimatedScale(
              scale: picked ? 0.95 : 1,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (url == null)
                      blank
                    else
                      ColoredBox(
                        color: AppColorScheme.surfaceVariant,
                        child: Padding(
                          padding: EdgeInsets.all(contain ? 14 : 0),
                          child: OfflineAwareImage(
                            imageUrl: url,
                            fit: contain ? BoxFit.contain : BoxFit.cover,
                            placeholder: (_, _) => const SizedBox.shrink(),
                            errorWidget: (_, _, _) => blank,
                          ),
                        ),
                      ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          width: picked ? 3 : 1,
                          color: picked
                              ? AppColorScheme.accent
                              : on.withValues(alpha: 0.1),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 8,
                      end: 8,
                      child: AnimatedScale(
                        scale: picked ? 1 : 0,
                        duration: const Duration(milliseconds: 320),
                        curve: picked ? Curves.elasticOut : Curves.easeIn,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColorScheme.accent,
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: AppColorScheme.onAccent,
                          ),
                        ),
                      ),
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(onTap: onTap),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 12,
              height: 1.4,
              color: on.withValues(alpha: picked ? 0.95 : 0.6),
            ),
          ),
        ],
      ),
    );
  }
}
