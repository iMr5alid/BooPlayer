import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../auth/repositories/user_repository.dart';
import '../../../booplayer/viewer_profile.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/amber/amber_avatars.dart';
import '../../widgets/amber/gold_button.dart';
import '../../widgets/amber/amber_page_header.dart';
import '../../widgets/amber/amber_surface.dart';
import '../../widgets/bidi_text.dart';
import '../../widgets/bottom_nav/bottom_nav_tab.dart';
import '../../widgets/credential_field.dart';
import '../../widgets/focus/request_initial_focus.dart';

String? _viewerId() => GetIt.instance.isRegistered<UserRepository>()
    ? GetIt.instance<UserRepository>().currentUser?.id
    : null;

/// Offers whoever is signed in a name and an avatar, the first time only.
Future<void> offerViewerProfile(BuildContext context) async {
  final userId = _viewerId();
  if (!ViewerProfiles.instance.shouldAsk(userId)) return;
  await _open(context, ViewerProfileScreen(userId: userId!, welcomes: true));
}

/// Opens the same page to change them.
Future<void> editViewerProfile(BuildContext context) async {
  final userId = _viewerId();
  if (userId == null) return;
  await _open(context, ViewerProfileScreen(userId: userId));
}

Future<void> _open(BuildContext context, Widget page) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => page));

/// A name and an avatar to go by. Both can be left out.
class ViewerProfileScreen extends StatefulWidget {
  final String userId;

  /// Greets the viewer once they're done, for the first time here.
  final bool welcomes;

  const ViewerProfileScreen({
    super.key,
    required this.userId,
    this.welcomes = false,
  });

  @override
  State<ViewerProfileScreen> createState() => _ViewerProfileScreenState();
}

class _ViewerProfileScreenState extends State<ViewerProfileScreen> {
  static const _widest = 560.0;

  late final _name = TextEditingController(
    text: ViewerProfiles.instance.of(widget.userId)?.name ?? '',
  );
  final _nameFocus = FocusNode(debugLabel: 'ViewerName');
  late String? _avatar = ViewerProfiles.instance.avatarOf(widget.userId);
  late bool _women = AmberAvatars.women.contains(_avatar);
  bool _greeting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Ready before the other tab is opened, so none of them pops in.
    for (final id in [...AmberAvatars.men, ...AmberAvatars.women]) {
      unawaited(precacheImage(AmberAvatars.image(id), context));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  bool get _picked => _name.text.trim().isNotEmpty || _avatar != null;

  Future<void> _done() async {
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(
      ViewerProfiles.instance.save(
        widget.userId,
        name: _name.text,
        avatar: _avatar,
      ),
    );
    if (widget.welcomes && _picked) {
      setState(() => _greeting = true);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _pick(String id) {
    unawaited(HapticFeedback.selectionClick());
    setState(() => _avatar = _avatar == id ? null : id);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Going back is skipping it, and it isn't offered again.
    onPopInvokedWithResult: (popped, _) {
      if (popped && widget.welcomes && !_greeting) {
        unawaited(ViewerProfiles.instance.save(widget.userId));
      }
    },
    child: Scaffold(
      backgroundColor: AppColorScheme.background,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        child: _greeting
            ? _Welcome(
                key: const ValueKey('welcome'),
                userId: widget.userId,
                onStart: () => Navigator.of(context).pop(),
              )
            : amberTv
            ? RequestInitialFocus(child: _form(context))
            : _form(context),
      ),
    ),
  );

  Widget _form(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onBackground;
    final heading = Theme.of(context).textTheme.titleLarge
        ?.copyWith(color: on, fontSize: 21, fontWeight: FontWeight.w700);
    return Column(
      key: const ValueKey('form'),
      children: [
        if (!widget.welcomes)
          AmberPageHeader(
            title: l10n.viewerEdit,
            onBack: () => Navigator.of(context).pop(),
          ),
        Expanded(
          child: SafeArea(
            top: widget.welcomes,
            bottom: false,
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                20,
                widget.welcomes ? 36 : 12,
                20,
                20,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _widest),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.viewerNameTitle, style: heading),
                      const SizedBox(height: 12),
                      if (amberTv)
                        CredentialField(
                          controller: _name,
                          focusNode: _nameFocus,
                          label: l10n.name,
                        )
                      else
                        ListenableBuilder(
                          listenable: _name,
                          builder: (context, _) => TextField(
                            controller: _name,
                            maxLength: ViewerProfiles.longestName,
                            textInputAction: TextInputAction.done,
                            textCapitalization: TextCapitalization.words,
                            autofillHints: const [AutofillHints.givenName],
                            textDirection: _name.text.isEmpty
                                ? null
                                : textDirectionOf(_name.text),
                            style: TextStyle(color: on, fontSize: 18),
                            cursorColor: AppColorScheme.accent,
                            decoration: InputDecoration(
                              hintText: l10n.name,
                              counterText: '',
                              filled: true,
                              fillColor: on.withValues(alpha: 0.09),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 16,
                              ),
                              border: const OutlineInputBorder(
                                borderRadius: BorderRadius.all(
                                  Radius.circular(999),
                                ),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(999),
                                ),
                                borderSide: BorderSide(
                                  color: AppColorScheme.accent,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(height: 34),
                      Text(l10n.viewerAvatarTitle, style: heading),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          _tab(l10n.viewerAvatarMen, women: false),
                          const SizedBox(width: 22),
                          _tab(l10n.viewerAvatarWomen, women: true),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _faces(l10n),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListenableBuilder(
                  listenable: _name,
                  builder: (context, _) => GoldButton(
                    label: widget.welcomes ? l10n.next : l10n.save,
                    onPressed: widget.welcomes && !_picked ? null : _done,
                  ),
                ),
                if (widget.welcomes)
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(
                      l10n.viewerSkip,
                      style: TextStyle(
                        color: on.withValues(alpha: 0.75),
                        fontSize: 16,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _tab(String label, {required bool women}) {
    final chosen = _women == women;
    final color = chosen
        ? AppColorScheme.accent
        : AppColorScheme.onBackground.withValues(alpha: 0.6);
    return Semantics(
      button: true,
      selected: chosen,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _women = women),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 17,
              fontWeight: chosen ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _faces(AppLocalizations l10n) {
    final faces = _women ? AmberAvatars.women : AmberAvatars.men;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: GridView.count(
        key: ValueKey(_women),
        crossAxisCount: 4,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        shrinkWrap: true,
        primary: false,
        padding: const EdgeInsets.all(5),
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final (index, id) in faces.indexed)
            _Face(
              id: id,
              label: l10n.viewerAvatarNumber(index + 1),
              chosen: id == _avatar,
              dimmed: _avatar != null && id != _avatar,
              onTap: () => _pick(id),
            ),
        ],
      ),
    );
  }
}

class _Face extends StatelessWidget {
  final String id;
  final String label;
  final bool chosen;
  final bool dimmed;
  final VoidCallback onTap;

  const _Face({
    required this.id,
    required this.label,
    required this.chosen,
    required this.dimmed,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: AmberTvRing(
      child: InkResponse(
        key: ValueKey('avatar-$id'),
        onTap: onTap,
        focusColor: Colors.transparent,
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
        child: AnimatedScale(
          scale: chosen ? 1.08 : 1,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: EdgeInsets.all(chosen ? 3 : 0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: chosen ? AppColorScheme.accent : const Color(0x00000000),
                width: 3,
                strokeAlign: BorderSide.strokeAlignOutside,
              ),
            ),
            child: AnimatedOpacity(
              opacity: dimmed ? 0.55 : 1,
              duration: const Duration(milliseconds: 200),
              child: ClipOval(child: AmberAvatarFace(id: id)),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Greets the viewer by the name and the avatar they picked.
class _Welcome extends StatelessWidget {
  final String userId;
  final VoidCallback onStart;

  const _Welcome({super.key, required this.userId, required this.onStart});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final account = GetIt.instance.isRegistered<UserRepository>()
        ? GetIt.instance<UserRepository>().currentUser?.name ?? ''
        : '';
    final name = ViewerProfiles.instance.nameOf(userId, account);
    final still = MediaQuery.disableAnimationsOf(context);
    final face = math.min(
      190.0,
      MediaQuery.sizeOf(context).shortestSide * 0.45,
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 10),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: TweenAnimationBuilder(
                  tween: Tween(begin: still ? 1.0 : 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 900),
                  builder: (context, t, child) {
                    double part(double from, double to, Curve curve) => curve
                        .transform(((t - from) / (to - from)).clamp(0.0, 1.0));
                    return FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Opacity(
                            opacity: part(0, 0.4, Curves.easeOut),
                            child: Text(
                              l10n.viewerWelcome,
                              style: text.headlineLarge?.copyWith(
                                color: AppColorScheme.accent,
                                fontSize: 38,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 30),
                          Transform.scale(
                            scale:
                                0.6 + 0.4 * part(0.1, 0.8, Curves.easeOutBack),
                            child: Opacity(
                              opacity: part(0.1, 0.5, Curves.easeOut),
                              child: BottomNavAvatar(
                                imageUrl: null,
                                name: name,
                                avatar: ViewerProfiles.instance.avatarOf(
                                  userId,
                                ),
                                size: face,
                                ring: AppColorScheme.accent,
                                fallbackColor: AppColorScheme.accent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          Opacity(
                            opacity: part(0.5, 1, Curves.easeOut),
                            child: BidiText(
                              name,
                              maxLines: 1,
                              style: text.headlineMedium?.copyWith(
                                color: AppColorScheme.onBackground,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            GoldButton(label: l10n.viewerStart, onPressed: onStart),
          ],
        ),
      ),
    );
  }
}
