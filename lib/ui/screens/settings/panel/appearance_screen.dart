part of '../settings_side_panel.dart';

class _AppearanceScreen extends StatefulWidget {
  const _AppearanceScreen();

  @override
  State<_AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends State<_AppearanceScreen> {
  final _appearanceScope = FocusScopeNode(
    debugLabel: 'AppearanceSettingsScope',
    traversalEdgeBehavior: TraversalEdgeBehavior.stop,
  );

  @override
  void initState() {
    super.initState();
    if (GetIt.instance.isRegistered<PosterBadgeRepository>()) {
      unawaited(GetIt.instance<PosterBadgeRepository>().checkAvailable());
    }
  }

  @override
  void dispose() {
    _appearanceScope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad =
        (PlatformDetection.isTV ? 96.0 : 24.0) +
        MediaQuery.paddingOf(context).bottom;
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: buildSettingsAppBar(context, Text(l10n.appearance)),
      body: FocusScope(
        node: _appearanceScope,
        // Rebuild on preference changes so the Glass Quality tile appears or
        // disappears the moment the glass theme is selected or replaced.
        child: ListenableBuilder(
          listenable: Listenable.merge([
            GetIt.instance<UserPreferences>(),
            if (GetIt.instance.isRegistered<PosterBadgeRepository>())
              GetIt.instance<PosterBadgeRepository>().available,
          ]),
          builder: (context, _) => ListView(
            padding: EdgeInsets.only(bottom: bottomPad),
            children: [
              // This app's own bar is the same for everyone.
              if (!amberLook || GamepadNavigationScope.isConfigurable) ...[
                _SectionHeader(l10n.navigation),
                adaptiveListSection(
                  children: [
                    if (!amberLook)
                      _TvSettingsListTile(
                        autofocus: true,
                        leading: const Icon(Icons.view_sidebar),
                        title: Text(l10n.navigationBar),
                        subtitle: Text(l10n.navbarStyleToolbarAppearance),
                        onTap: () => context.pushSettingsScreen(
                          const _NavigationCategoryScreen(),
                        ),
                      ),
                    if (GamepadNavigationScope.isConfigurable)
                      SwitchPreferenceTile(
                        preference: UserPreferences.gamepadNavigationEnabled,
                        title: l10n.gamepadNavigation,
                        subtitle: l10n.gamepadNavigationDescription,
                        icon: Icons.sports_esports_outlined,
                      ),
                  ],
                ),
              ],
              _SectionHeader(l10n.layout),
              adaptiveListSection(
                children: [
                  _TvSettingsListTile(
                    leading: const Icon(Icons.home),
                    title: Text(l10n.homeScreen),
                    subtitle: Text(l10n.settingsHomeScreenSubtitle),
                    onTap: () => context.pushSettingsScreen(
                      const _HomeScreenCategoryScreen(),
                    ),
                  ),
                  _TvSettingsListTile(
                    leading: const Icon(Icons.video_library),
                    title: Text(l10n.libraries),
                    subtitle: Text(l10n.settingsLibrariesEntrySubtitle),
                    onTap: () => context.pushSettingsScreen(
                      const _LibrariesCategoryScreen(),
                    ),
                  ),
                  _TvSettingsListTile(
                    leading: const Icon(Icons.article_outlined),
                    title: Text(l10n.detailsPage),
                    subtitle: Text(l10n.settingsDetailsPageSubtitle),
                    onTap: () => context.pushSettingsScreen(
                      const _DetailsScreenSettingsScreen(),
                    ),
                  ),
                ],
              ),
              // The app's own look is the only one it wears.
              if (!AppScope.current.ownInterface) ...[
              _SectionHeader(l10n.theme),
              adaptiveListSection(
                children: [
                  EnumPreferenceTile<InterfaceStyle>(
                    preference: UserPreferences.interfaceStyle,
                    title: l10n.interfaceStyle,
                    description: l10n.interfaceStyleSubtitle,
                    icon: Icons.devices_outlined,
                    labelOf: (v) => switch (v) {
                      InterfaceStyle.automatic => l10n.interfaceStyleAutomatic,
                      InterfaceStyle.apple => l10n.interfaceStyleApple,
                      InterfaceStyle.material => l10n.interfaceStyleMaterial,
                    },
                  ),
                  if (AppIconService.isAvailable) const _AppIconPickerTile(),
                  _TvSettingsListTile(
                    leading: const Icon(Icons.palette_outlined),
                    title: Text(l10n.settingsAppearanceTheme),
                    subtitle: Text(l10n.settingsAppearanceThemeSubtitle),
                    onTap: () => context.pushSettingsScreen(
                      const AppearanceThemeScreen(),
                    ),
                  ),
                  if (AppColorScheme.isGlass ||
                      AppColorScheme.navSurface == ThemeNavSurface.glass)
                    EnumPreferenceTile<GlassQualityMode>(
                      preference: UserPreferences.glassQuality,
                      title: l10n.glassQuality,
                      description: l10n.glassQualitySubtitle,
                      icon: Icons.blur_on,
                      labelOf: (v) => switch (v) {
                        GlassQualityMode.auto => l10n.glassQualityAuto,
                        GlassQualityMode.full => l10n.glassQualityFull,
                        GlassQualityMode.reduced => l10n.glassQualityReduced,
                      },
                    ),
                  EnumPreferenceTile<AppTheme>(
                    preference: UserPreferences.focusColor,
                    title: l10n.focusBorderColor,
                    icon: Icons.border_color,
                    labelOf: (v) => v == AppTheme.themeDefault
                        ? l10n.focusColorThemeDefault
                        : _formatCamelCaseLabel(v.name),
                  ),
                  _TvSettingsListTile(
                    leading: const Icon(Icons.storefront_outlined),
                    title: Text(l10n.themeStore),
                    subtitle: Text(l10n.themeStoreSubtitle),
                    onTap: () =>
                        context.pushSettingsScreen(const ThemeStoreScreen()),
                  ),
                  _TvSettingsListTile(
                    leading: const Icon(Icons.download_outlined),
                    title: Text(l10n.savedThemesTitle),
                    subtitle: Text(l10n.savedThemesManageSubtitle),
                    onTap: () =>
                        context.pushSettingsScreen(const SavedThemesScreen()),
                  ),
                  if (_showThemeEditorEntry)
                    _TvSettingsListTile(
                      leading: const Icon(Icons.brush),
                      title: Text(l10n.themeEditor),
                      subtitle: Text(l10n.themeEditorSubtitle),
                      onTap: () => unawaited(_openThemeEditor(context)),
                    ),
                ],
              ),
              ],
              _SectionHeader(l10n.display),
              if (AppScope.current.ownInterface)
                adaptiveListSection(
                  children: [
                    const _ArabicTitlesTile(),
                    if (amberTv) const _TvGrowingTile(),
                    if (Tmdb.instance.ready)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        child: Text(
                          l10n.titleSource,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: AppColorScheme.onSurface.withValues(
                                  alpha: 0.55,
                                ),
                              ),
                        ),
                      )
                    else
                      _TvSettingsListTile(
                        leading: const Icon(Icons.image_search_rounded),
                        title: Text(l10n.arabicArtCheck),
                        subtitle: Text(l10n.arabicArtCheckNote),
                        onTap: () => context.pushSettingsScreen(
                          const ArabicArtCheckScreen(),
                        ),
                      ),
                  ],
                ),
              if (!PlatformDetection.useMobileUi)
                adaptiveListSection(
                  children: [
                    SwitchPreferenceTile(
                      preference: UserPreferences.cardFocusExpansion,
                      title: l10n.focusExpansionAnimation,
                      subtitle: l10n.scaleFocusedCards,
                      icon: Icons.zoom_in,
                    ),
                  ],
                ),
              adaptiveListSection(
                children: [
                  if (PlatformDetection.canOverrideInterfaceLayout)
                    EnumPreferenceTile<InterfaceLayout>(
                      preference: UserPreferences.interfaceLayout,
                      title: l10n.interfaceLayout,
                      description: l10n.interfaceLayoutSubtitle,
                      icon: Icons.tv_outlined,
                      // Only the layouts this platform reaches on its own,
                      // since the other pairings have never run.
                      values: [
                        InterfaceLayout.automatic,
                        InterfaceLayout.tv,
                        if (PlatformDetection.isDesktop)
                          InterfaceLayout.desktop,
                        if (PlatformDetection.canUsePhoneLayout)
                          InterfaceLayout.phone,
                      ],
                      labelOf: (v) => switch (v) {
                        InterfaceLayout.automatic =>
                          l10n.interfaceLayoutAutomatic,
                        InterfaceLayout.tv => l10n.interfaceLayoutTv,
                        InterfaceLayout.desktop => l10n.interfaceLayoutDesktop,
                        InterfaceLayout.phone => l10n.interfaceLayoutPhone,
                      },
                    ),
                  EnumPreferenceTile<DesktopUiScale>(
                    preference: UserPreferences.desktopUiScale,
                    title: l10n.desktopUiScale,
                    icon: Icons.zoom_out_map,
                    labelOf: (v) => switch (v) {
                      DesktopUiScale.small => l10n.small,
                      DesktopUiScale.medium => l10n.medium,
                      DesktopUiScale.large => l10n.large,
                      DesktopUiScale.extraLarge => l10n.extraLarge,
                      DesktopUiScale.grandparents => l10n.uiScaleGrandparents,
                      DesktopUiScale.greatGrandparents =>
                        l10n.uiScaleGreatGrandparents,
                    },
                    onChanged: _pushPersonalizationSync,
                  ),
                  EnumPreferenceTile<OledMode>(
                    preference: UserPreferences.oledMode,
                    title: l10n.oledMode,
                    description: l10n.oledModeSubtitle,
                    icon: Icons.contrast,
                    labelOf: (v) => switch (v) {
                      OledMode.off => l10n.off,
                      OledMode.subtle => l10n.oledModeSubtle,
                      OledMode.vivid => l10n.oledModeVivid,
                    },
                    onChanged: _pushPersonalizationSync,
                  ),
                  SliderPreferenceTile(
                    preference: UserPreferences.browsingBackgroundBlurAmount,
                    title: l10n.browsingBackgroundBlur,
                    icon: Icons.blur_circular,
                    min: 0,
                    max: 25,
                    divisions: 25,
                    labelOf: (v) => '$v',
                    onChangeEnd: _pushPersonalizationSync,
                  ),
                  EnumPreferenceTile<WatchedIndicatorBehavior>(
                    preference: UserPreferences.watchedIndicatorBehavior,
                    title: l10n.watchedIndicators,
                    icon: Icons.check_circle,
                    labelOf: (v) => switch (v) {
                      WatchedIndicatorBehavior.always => l10n.always,
                      WatchedIndicatorBehavior.hideUnwatched =>
                        l10n.hideUnwatched,
                      WatchedIndicatorBehavior.episodesOnly =>
                        l10n.episodesOnly,
                      WatchedIndicatorBehavior.never => l10n.never,
                    },
                  ),
                  // Only when the server gives this person labels, since it
                  // would switch nothing otherwise.
                  if (_posterLabelsAvailable)
                    SwitchPreferenceTile(
                      preference: UserPreferences.showPosterLabels,
                      title: l10n.showPosterLabels,
                      subtitle: l10n.showPosterLabelsSubtitle,
                      icon: Icons.label_outline,
                    ),
                ],
              ),
              if (!PlatformDetection.useMobileUi) ...[
                _SectionHeader(l10n.settingsMotionSection),
                adaptiveListSection(
                  children: [
                    EnumPreferenceTile<PageTransitionSpeed>(
                      preference: UserPreferences.pageTransitionSpeed,
                      title: l10n.pageTransitions,
                      description: l10n.pageTransitionsSubtitle,
                      icon: Icons.animation_outlined,
                      labelOf: (v) => switch (v) {
                        PageTransitionSpeed.slow => l10n.pageTransitionFadeLong,
                        PageTransitionSpeed.medium => l10n.pageTransitionFadeMedium,
                        PageTransitionSpeed.fast => l10n.pageTransitionFadeShort,
                        PageTransitionSpeed.off => l10n.pageTransitionFadeNone,
                      },
                    ),
                    EnumPreferenceTile<NavigationAnimationSpeed>(
                      preference: UserPreferences.navigationAnimationSpeed,
                      title: l10n.navigationSpeed,
                      description: l10n.navigationSpeedSubtitle,
                      icon: Icons.speed_outlined,
                      labelOf: (v) => switch (v) {
                        NavigationAnimationSpeed.extraSlow =>
                          l10n.animationSpeedExtraSlow,
                        NavigationAnimationSpeed.slow =>
                          l10n.animationSpeedSlow,
                        NavigationAnimationSpeed.medium =>
                          l10n.animationSpeedMedium,
                        NavigationAnimationSpeed.fast =>
                          l10n.animationSpeedFast,
                      },
                    ),
                  ],
                ),
              ],
              _SectionHeader(l10n.extras),
              adaptiveListSection(
                children: [
                  _TvSettingsListTile(
                    leading: const Icon(Icons.auto_awesome),
                    title: Text(l10n.seasonalEffects),
                    subtitle: Text(l10n.seasonalEffectsDescription),
                    onTap: () => context.pushSettingsScreen(
                      const _SeasonalEffectsScreen(),
                    ),
                  ),
                  // The app's own look has one loading ring.
                  if (!AppScope.current.ownInterface)
                    _TvSettingsListTile(
                      leading: const Icon(Icons.motion_photos_on_outlined),
                      title: Text(l10n.loadingAnimation),
                      subtitle: Text(l10n.loadingAnimationDescription),
                      onTap: () => context.pushSettingsScreen(
                        const _LoadingAnimationScreen(),
                      ),
                    ),
                  if (PlatformDetection.isTV)
                    _TvSettingsListTile(
                      leading: const Icon(Icons.wallpaper),
                      title: Text(l10n.screensaver),
                      subtitle: Text(l10n.enableBuiltInScreensaver),
                      onTap: () => context.pushSettingsScreen(
                        const ScreensaverSettingsScreen(),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

bool get _posterLabelsAvailable =>
    GetIt.instance.isRegistered<PosterBadgeRepository>() &&
    GetIt.instance<PosterBadgeRepository>().available.value == true;

/// Whether films and shows go by their Arabic names.
class _ArabicTitlesTile extends StatelessWidget {
  const _ArabicTitlesTile();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: WorkTitles.instance,
      builder: (context, _) => TvFocusHighlight(
        builder: (context, focused) => SwitchListTile.adaptive(
          secondary: buildSettingsLeadingIconShell(
            context,
            icon: const Icon(Icons.translate_rounded),
            focused: focused,
            iconColor:
                Theme.of(context).iconTheme.color ?? AppColorScheme.onSurface,
          ),
          title: Text(l10n.arabicTitles),
          subtitle: Text(l10n.arabicTitlesNote),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          value: WorkTitles.instance.arabic,
          onChanged: (on) => unawaited(WorkTitles.instance.setArabic(on)),
        ),
      ),
    );
  }
}

/// Which rows get larger under the remote.
class _TvGrowingTile extends StatelessWidget {
  const _TvGrowingTile();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String label(TvGrowing growing) => switch (growing) {
      TvGrowing.all => l10n.tvGrowAll,
      TvGrowing.numbered => l10n.tvGrowTop,
      TvGrowing.none => l10n.tvGrowNone,
    };
    return ListenableBuilder(
      listenable: TvGrowth.instance,
      builder: (context, _) => TvFocusHighlight(
        builder: (context, focused) => ListTile(
          leading: buildSettingsLeadingIconShell(
            context,
            icon: const Icon(Icons.zoom_out_map_rounded),
            focused: focused,
            iconColor:
                Theme.of(context).iconTheme.color ?? AppColorScheme.onSurface,
          ),
          title: Text(l10n.tvGrowing),
          subtitle: Text(l10n.tvGrowingNote),
          isThreeLine: true,
          titleAlignment: ListTileTitleAlignment.center,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          trailing: buildSettingsSelectionBubble(
            context,
            label(TvGrowth.instance.growing),
            focused,
          ),
          onTap: () async {
            final picked = await showSettingsPicker<TvGrowing>(
              context,
              title: l10n.tvGrowing,
              values: TvGrowing.values,
              current: TvGrowth.instance.growing,
              labelOf: label,
            );
            if (picked != null) await TvGrowth.instance.choose(picked);
          },
        ),
      ),
    );
  }
}
