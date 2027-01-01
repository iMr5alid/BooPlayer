import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:go_router/go_router.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../auth/models/login_state.dart';
import '../../../auth/repositories/auth_repository.dart';
import '../../../auth/repositories/server_repository.dart';
import '../../../auth/repositories/session_repository.dart';
import '../../../booplayer/trial.dart';
import '../../../data/services/media_server_client_factory.dart';
import '../../../l10n/app_localizations.dart';
import '../../../util/platform_detection.dart';
import '../../navigation/destinations.dart';
import '../../widgets/app_brand.dart';
import '../../widgets/credential_field.dart';
import '../../widgets/focus/request_initial_focus.dart';
import '../../widgets/login_scaffold.dart';

/// Opens the testers' library with a code.
typedef TrialEntry = Future<TrialAnswer> Function(String code);

enum TrialAnswer { opened, wrongCode, noAnswer }

/// The only way into a testers' build: a code, which is an account on the one
/// server it's for. Says so instead once the build's days are over.
class TrialScreen extends StatefulWidget {
  /// For tests. Signs in to the server without one.
  final TrialEntry? enter;

  const TrialScreen({super.key, this.enter});

  @override
  State<TrialScreen> createState() => _TrialScreenState();
}

class _TrialScreenState extends State<TrialScreen> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  final _enterFocus = FocusNode();
  bool _busy = false;
  bool _keyboardUp = false;
  TrialAnswer? _answer;

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    _enterFocus.dispose();
    super.dispose();
  }

  Future<void> _enter() async {
    final code = Trial.clean(_code.text);
    if (code.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _answer = null;
    });
    var answer = TrialAnswer.noAnswer;
    try {
      answer = await (widget.enter ?? _signIn)(code);
    } catch (_) {
      // Says that the server didn't answer.
    }
    if (!mounted) return;
    if (answer == TrialAnswer.opened) {
      context.go(Destinations.home);
      return;
    }
    setState(() {
      _busy = false;
      _answer = answer;
    });
  }

  static Future<TrialAnswer> _signIn(String code) async {
    final servers = GetIt.instance<ServerRepository>();
    await servers.loadStoredServers();
    final server = await servers.addServer(Trial.current.server);
    if (server == null) return TrialAnswer.noAnswer;
    final state = await GetIt.instance<AuthRepository>().authenticate(
      client: GetIt.instance<MediaServerClientFactory>().getClient(
        serverId: server.id,
        serverType: server.serverType,
        baseUrl: server.address,
      ),
      serverId: server.id,
      username: code,
      password: code,
    );
    switch (state) {
      case Authenticated(:final userId):
        await Trial.current.entered(server.id);
        final opened = await GetIt.instance<SessionRepository>()
            .switchCurrentSession(
              serverId: server.id,
              userId: userId,
              username: code,
              password: code,
            );
        return opened ? TrialAnswer.opened : TrialAnswer.noAnswer;
      case SignInForbidden() ||
          RequireSignIn() ||
          ApiClientError(statusCode: 400 || 401 || 403):
        return TrialAnswer.wrongCode;
      default:
        return TrialAnswer.noAnswer;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Trial.current,
    builder: (context, _) {
      final ended = Trial.current.hasEnded;
      return RequestInitialFocus(
        targetNode: ended ? null : _codeFocus,
        child: LoginScaffold(
          maxWidth: 480,
          header: const Padding(
            padding: EdgeInsets.only(bottom: 24),
            child: AppBrand(height: 80),
          ),
          footer: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: PlatformDetection.isTV && _keyboardUp ? 280 : 0,
          ),
          child: ended ? _over(context) : _entry(context),
        ),
      );
    },
  );

  Widget _over(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _words(l10n.trialEndedTitle, l10n.trialEndedText);
  }

  Widget _words(String title, String text) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        title,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColorScheme.onSurface,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          height: 1.5,
          color: AppColorScheme.onSurface.withValues(alpha: 0.7),
        ),
      ),
    ],
  );

  Widget _entry(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _words(l10n.trialCodeTitle, l10n.trialCodeText),
        const SizedBox(height: 24),
        CredentialField(
          controller: _code,
          focusNode: _codeFocus,
          label: l10n.trialCodeLabel,
          enabled: !_busy,
          down: _enterFocus,
          onSubmitted: _enter,
          onKeyboardVisibilityChanged: (up) => setState(() => _keyboardUp = up),
        ),
        if (_answer case final answer?) ...[
          const SizedBox(height: 12),
          Text(
            answer == TrialAnswer.wrongCode
                ? l10n.trialWrongCode
                : l10n.trialNoAnswer,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColorScheme.statusRequested),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          focusNode: _enterFocus,
          onPressed: _busy ? null : _enter,
          style:
              FilledButton.styleFrom(
                backgroundColor: AppColorScheme.accent,
                foregroundColor: AppColorScheme.onAccent,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ).copyWith(
                // The ring a remote needs to find the button by.
                side: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.focused)
                      ? BorderSide(color: AppColorScheme.onSurface, width: 2)
                      : null,
                ),
              ),
          child: _busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.trialEnter),
        ),
      ],
    );
  }
}
