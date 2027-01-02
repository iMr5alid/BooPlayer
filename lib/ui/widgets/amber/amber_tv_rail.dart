import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../booplayer/boo_icons.dart';
import '../../../l10n/app_localizations.dart';
import '../../../preference/bottom_nav_tabs.dart';
import '../../../util/focus/dpad_keys.dart';
import '../../../util/focus/key_event_utils.dart';
import '../../../util/game_library.dart';
import '../../../util/tv_ui_scale.dart';
import '../../navigation/destinations.dart';
import '../../navigation/route_lifecycle_observer.dart';
import '../../screens/amber/amber_tv_surprise.dart';
import '../../screens/settings/settings_side_panel.dart';
import '../bidi_text.dart';
import '../bottom_nav/bottom_nav_controller.dart';
import '../bottom_nav/bottom_nav_destinations.dart';
import '../bottom_nav/bottom_nav_model.dart';
import '../bottom_nav/bottom_nav_tab.dart';
import '../left_sidebar.dart';
import '../nav_styles/nav_back_guard.dart';
import '../navigation_layout.dart';
import '../settings/settings_panel.dart';
import 'amber_cards.dart';
import 'tv_rows.dart';

/// Where the TV's menu goes, in the order it's read.
enum TvRailTab {
  home(BooIcons.home, BooIcons.homeFill),
  search(BooIcons.search, BooIcons.searchFill),
  explore(BooIcons.explore, BooIcons.exploreFill),
  surprise(BooIcons.shuffle, BooIcons.shuffle),
  libraries(BooIcons.library, BooIcons.libraryFill),
  settings(BooIcons.settings, BooIcons.settingsFill);

  const TvRailTab(this.icon, this.activeIcon);

  final String icon;
  final String activeIcon;

  String label(AppLocalizations l10n) => switch (this) {
    home => l10n.home,
    search => l10n.search,
    explore => l10n.exploreTitle,
    surprise => l10n.shufflePickSurprise,
    libraries => l10n.libraries,
    settings => l10n.settings,
  };

  /// Whether [route] is one of its screens.
  bool isAt(String route) => switch (this) {
    home => route == Destinations.home,
    search => route == Destinations.find,
    explore => route == Destinations.search,
    libraries => bottomNavTabMatchesRoute(BottomNavTab.libraries, route),
    surprise || settings => false,
  };
}

/// The TV's menu: bare icons down the side the page reads from, under the
/// viewer's picture. With the remote on it, it widens and says their names.
///
/// One node holds the remote for the whole column, so a page moving the focus
/// around never ends up in it by accident.
class AmberTvRail extends StatefulWidget {
  final String? activeRoute;

  /// Around the page, to give the remote back to.
  final FocusNode contentFocusNode;

  const AmberTvRail({
    super.key,
    this.activeRoute,
    required this.contentFocusNode,
  });

  @override
  State<AmberTvRail> createState() => _AmberTvRailState();
}

class _AmberTvRailState extends State<AmberTvRail> with RouteAware {
  final _node = FocusNode(debugLabel: 'AmberTvRail', skipTraversal: true);
  final _libraryScroll = ScrollController();

  // Knows the libraries the viewer may see and their picture.
  late final _nav = BottomNavController();

  late final VoidCallback _focusTabs = () => _enter(_activeTab);
  late final VoidCallback _focusAvatar = () => _enter(-1);
  VoidCallback? _tabsBefore;
  VoidCallback? _avatarBefore;
  FocusNode? _pageFocus;

  /// The entry the remote is on. -1 is the viewer's picture.
  int _at = 0;

  /// Set while the libraries stand in the place of the pages.
  bool _inLibraries = false;
  int _library = 0;

  bool get _open => _node.hasFocus;

  /// Whether it's on the right, with the page to the left of it.
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  int get _activeTab {
    final route = widget.activeRoute ?? '';
    final at = TvRailTab.values.indexWhere((tab) => tab.isAt(route));
    return at < 0 ? 0 : at;
  }

  @override
  void initState() {
    super.initState();
    _tabsBefore = NavigationLayout.focusNavbarNotifier.value;
    _avatarBefore = NavigationLayout.focusNavbarAvatarNotifier.value;
    _takeOver();
    NavigationLayout.chromeFocusRoots.add(_node);
    _node.addListener(_onFocus);
    FocusManager.instance.addListener(_followPage);
  }

  void _takeOver() {
    NavigationLayout.focusNavbarNotifier.value = _focusTabs;
    NavigationLayout.focusNavbarAvatarNotifier.value = _focusAvatar;
  }

  // The page over this one had a menu of its own.
  @override
  void didPopNext() => _takeOver();

  @override
  void dispose() {
    final tabs = NavigationLayout.focusNavbarNotifier;
    if (identical(tabs.value, _focusTabs)) tabs.value = _tabsBefore;
    final avatar = NavigationLayout.focusNavbarAvatarNotifier;
    if (identical(avatar.value, _focusAvatar)) avatar.value = _avatarBefore;
    NavigationLayout.chromeFocusRoots.remove(_node);
    FocusManager.instance.removeListener(_followPage);
    if (_node.hasFocus) LeftSidebar.isFocusedNotifier.value = false;
    _node
      ..removeListener(_onFocus)
      ..dispose();
    _libraryScroll.dispose();
    _nav.dispose();
    super.dispose();
  }

  void _followPage() {
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null || _node.hasFocus || primary is FocusScopeNode) return;
    _pageFocus = primary;
  }

  void _onFocus() {
    LeftSidebar.isFocusedNotifier.value = _node.hasFocus;
    setState(() {
      if (!_node.hasFocus) _inLibraries = false;
    });
  }

  void _enter(int at) {
    if (!mounted) return;
    setState(() {
      _at = at;
      _inLibraries = false;
    });
    _node.requestFocus();
  }

  static bool _canTake(FocusNode node) {
    final context = node.context;
    return node.canRequestFocus && context != null && context.mounted;
  }

  /// Gives the remote back to the page, to the place it left. False when
  /// nothing there can take it.
  bool _leave() {
    if (NavigationLayout.focusDetailsPlayButton()) return true;
    final before = _pageFocus;
    if (before != null && _canTake(before)) {
      before.requestFocus();
      return true;
    }
    for (final node in widget.contentFocusNode.traversalDescendants) {
      if (node is FocusScopeNode || !_canTake(node)) continue;
      node.requestFocus();
      return true;
    }
    return false;
  }

  /// Whether Back is the menu's. Home opens the menu with Back, so there the
  /// next one leaves the app: going back to the page would never end.
  bool get _takesBack =>
      _open && (_inLibraries || !TvRailTab.home.isAt(widget.activeRoute ?? ''));

  /// Back closes the libraries first, and then the menu, and leaves the page
  /// beside it open.
  void _back() {
    if (_inLibraries) return setState(() => _inLibraries = false);
    if (!_leave()) unawaited(Navigator.of(context).maybePop());
  }

  // --- Keys ---------------------------------------------------------------

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final pressed = handleOneShotSelect(event, _press);
    if (pressed != KeyEventResult.ignored) return pressed;
    if (!event.isActionable) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key.isUpKey || key.isDownKey) {
      _step(key.isUpKey ? -1 : 1);
    } else if (!key.isLeftKey && !key.isRightKey) {
      return KeyEventResult.ignored;
    } else if (key.isLeftKey == _rtl) {
      _leave();
    }
    return KeyEventResult.handled;
  }

  void _step(int by) => setState(() {
    if (!_inLibraries) {
      _at = (_at + by).clamp(-1, TvRailTab.values.length - 1);
      return;
    }
    _library = (_library + by).clamp(0, _nav.navLibraries.length - 1);
    if (!_libraryScroll.hasClients) return;
    final position = _libraryScroll.position;
    unawaited(
      _libraryScroll.animateTo(
        ((_library + 0.5) * _slot - position.viewportDimension / 2).clamp(
          0,
          position.maxScrollExtent,
        ),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
      ),
    );
  });

  void _press() {
    if (_inLibraries) return _openLibrary(_library);
    if (_at < 0) {
      unawaited(context.push(Destinations.me));
      return;
    }
    _openTab(TvRailTab.values[_at]);
  }

  void _openTab(TvRailTab tab) {
    final route = widget.activeRoute ?? '';
    switch (tab) {
      case TvRailTab.home:
        final already = route == Destinations.home;
        openBottomNavHome(context, alreadyHome: already);
        if (already) _leave();
      case TvRailTab.search:
      case TvRailTab.explore:
        if (tab.isAt(route)) {
          _leave();
          return;
        }
        context.navigateTopLevel(
          tab == TvRailTab.search ? Destinations.find : Destinations.search,
        );
      case TvRailTab.surprise:
        unawaited(
          AmberTvSurprise.open(context).then((_) {
            if (mounted) _enter(TvRailTab.surprise.index);
          }),
        );
      case TvRailTab.libraries:
        if (_nav.navLibraries.isEmpty) return;
        setState(() {
          _inLibraries = true;
          _library = 0;
        });
      case TvRailTab.settings:
        unawaited(
          SettingsPanel.open(context, const SettingsSidePanel()).then((_) {
            if (mounted) _enter(TvRailTab.settings.index);
          }),
        );
    }
  }

  void _openLibrary(int index) {
    final library = _nav.navLibraries.elementAtOrNull(index);
    if (library == null) return;
    context.navigateTopLevel(
      libraryRoute(
        library.id,
        library.collectionType,
        library.name,
        serverId: library.serverId,
      ),
    );
  }

  // --- Drawing ------------------------------------------------------------

  static final double _slot = tvPx(76);
  static final double _square = tvPx(58);
  static final double _wide = tvPx(440);

  @override
  Widget build(BuildContext context) => RouteListener(
    listener: this,
    child: NavBackGuard(
      open: _takesBack,
      onClose: _back,
      child: Focus(
        focusNode: _node,
        onKeyEvent: _onKey,
        child: ListenableBuilder(
          listenable: _nav,
          builder: (context, _) => _column(context),
        ),
      ),
    ),
  );

  Widget _column(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onBackground;
    final base = AppColorScheme.background;
    final route = widget.activeRoute ?? '';
    final libraries = _nav.navLibraries;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: _open ? _wide : tvRailWidth,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
          colors: [
            base.withValues(alpha: _open ? 0.96 : 0),
            base.withValues(alpha: _open ? 0.9 : 0),
            base.withValues(alpha: 0),
          ],
          stops: const [0, 0.62, 1],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: tvPx(40),
            child: _entry(
              lit: _open && !_inLibraries && _at < 0,
              label: _nav.userName,
              onTap: () {
                _enter(-1);
                _press();
              },
              icon: BottomNavAvatar(
                imageUrl: _nav.userImageUrl,
                name: _nav.userName,
                avatar: _nav.avatar,
                size: tvPx(66),
                ring: _open && !_inLibraries && _at < 0
                    ? AppColorScheme.accent
                    : on.withValues(alpha: 0.18),
                fallbackColor: on,
              ),
            ),
          ),
          Positioned.fill(
            top: tvPx(140),
            bottom: tvPx(40),
            child: Center(
              child: _inLibraries
                  ? ListView.builder(
                      controller: _libraryScroll,
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemExtent: _slot,
                      itemCount: libraries.length,
                      itemBuilder: (context, index) => _entry(
                        lit: _open && index == _library,
                        label: libraries[index].name,
                        onTap: () => _openLibrary(index),
                        icon: Icon(
                          amberLibraryIcon(libraries[index].collectionType),
                          size: 21,
                          color: _open && index == _library
                              ? AppColorScheme.accent
                              : on,
                        ),
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final tab in TvRailTab.values)
                          _tab(tab, l10n, active: tab.isAt(route)),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tab(TvRailTab tab, AppLocalizations l10n, {required bool active}) {
    final on = AppColorScheme.onBackground;
    final lit = _open && _at == tab.index;
    return _entry(
      lit: lit,
      label: tab.label(l10n),
      selected: active,
      onTap: () {
        _enter(tab.index);
        _openTab(tab);
      },
      icon: Container(
        width: _square,
        height: _square,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? AppColorScheme.accent : null,
          borderRadius: BorderRadius.circular(tvPx(18)),
        ),
        child: BooIcon(
          active ? tab.activeIcon : tab.icon,
          size: tvPx(34),
          color: active
              ? AppColorScheme.onAccent
              : on.withValues(alpha: lit ? 1 : 0.8),
        ),
      ),
    );
  }

  Widget _entry({
    required bool lit,
    required String label,
    required Widget icon,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    final on = AppColorScheme.onBackground;
    return Semantics(
      button: true,
      selected: selected,
      focused: lit,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: double.infinity,
          height: _slot,
          child: Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              // A soft bar under the one the remote is on.
              PositionedDirectional(
                start: tvPx(22),
                end: tvPx(60),
                top: tvPx(4),
                bottom: tvPx(4),
                child: AnimatedOpacity(
                  opacity: lit ? 1 : 0,
                  duration: const Duration(milliseconds: 120),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: on.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(tvPx(24)),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: tvRailWidth,
                child: Center(child: icon),
              ),
              if (_open)
                PositionedDirectional(
                  start: tvRailWidth,
                  end: tvPx(80),
                  child: BidiText(
                    label,
                    maxLines: 1,
                    textAlign: TextAlign.start,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: on.withValues(alpha: lit ? 1 : 0.72),
                      fontWeight: lit || selected
                          ? FontWeight.w700
                          : FontWeight.w500,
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
