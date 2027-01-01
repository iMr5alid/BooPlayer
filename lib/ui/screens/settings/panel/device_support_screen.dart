part of '../settings_side_panel.dart';

/// What this TV plays as it is, a line for each.
class _DeviceSupportScreen extends StatelessWidget {
  const _DeviceSupportScreen();

  static bool get isOffered =>
      PlatformDetection.isTV &&
      (PlatformDetection.isAndroid || PlatformDetection.isAppleTV);

  /// Null where the device never said.
  static List<(String name, bool? supported, bool sound)> lines() {
    final hdr = PlatformDetection.hasDisplayHdrCapabilities;
    final sound = AudioCapabilityProfile.fromMap(
      PlatformDetection.audioCapabilitiesSnapshot,
    );
    final heard = PlatformDetection.hasAudioCapabilities;
    final video = PlatformDetection.mediaCodecCapabilitiesSnapshot.isNotEmpty;
    return [
      (
        '4K',
        video ? PlatformDetection.maxResolutionHevcWidth >= 3840 : null,
        false,
      ),
      ('HDR10', hdr ? PlatformDetection.supportsHdr10 : null, false),
      ('HDR10+', hdr ? PlatformDetection.supportsHdr10PlusDisplay : null, false),
      (
        'Dolby Vision',
        hdr ? PlatformDetection.supportsDolbyVision : null,
        false,
      ),
      ('HEVC', video ? PlatformDetection.supportsHevc : null, false),
      (
        'AV1',
        video
            ? PlatformDetection.isAndroid
                  ? PlatformDetection.supportsAv1Hardware
                  : PlatformDetection.supportsAv1
            : null,
        false,
      ),
      (
        'Dolby Atmos',
        heard
            ? sound.canPassthroughEac3 || sound.canPassthroughTrueHd
            : null,
        true,
      ),
      ('DTS', heard ? sound.canPassthroughDts : null, true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final model = PlatformDetection.deviceModel;
    return withCleanSettingsTypography(
      context,
      Scaffold(
        appBar: buildSettingsAppBar(context, Text(l10n.tvSupports)),
        body: ListView(
          children: [
            adaptiveListSection(
              children: [
                for (final (index, (name, supported, sound)) in lines().indexed)
                  _TvSettingsListTile(
                    autofocus: index == 0,
                    leading: Icon(
                      switch (supported) {
                        true => Icons.check_rounded,
                        false => Icons.close_rounded,
                        null => Icons.remove_rounded,
                      },
                      color: switch (supported) {
                        true => AppColorScheme.accent,
                        false => const Color(0xFFFF5A52),
                        null => null,
                      },
                    ),
                    title: Text(name, textDirection: TextDirection.ltr),
                    subtitle: Text(
                      switch (supported) {
                        true => l10n.tvSupported,
                        false when sound => l10n.tvSoundPlain,
                        false => l10n.tvNotSupported,
                        null => l10n.unknown,
                      },
                    ),
                    trailing: const SizedBox.shrink(),
                    onTap: () {},
                  ),
              ],
            ),
            adaptiveListSection(
              children: [
                _TvSettingsListTile(
                  leading: const Icon(Icons.tv),
                  title: Text(model ?? l10n.unknown),
                  subtitle: Text(
                    l10n.versionValue(
                      AppBeta.label(GetIt.instance<DeviceInfo>().appVersion),
                    ),
                  ),
                  trailing: const SizedBox.shrink(),
                  onTap: () {},
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
