import 'dart:async';

import 'package:flutter/material.dart';
import 'package:moonfin_design/moonfin_design.dart';

import '../../../data/services/emby_connect_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/amber/amber_number.dart' show amberNumberFont;
import '../../widgets/amber/gold_button.dart';
import '../../widgets/app_brand.dart';
import '../../widgets/login_scaffold.dart';
import '../../widgets/sign_in_qr_code.dart';

/// Signs a television in from a phone: a QR code that opens Emby's own page
/// there, and the code to enter on it. Nothing is typed with the remote.
class EmbyConnectCode extends StatefulWidget {
  final Future<EmbyConnectPin> Function() createPin;
  final Future<EmbyConnectPinState> Function(EmbyConnectPin pin) checkPin;

  /// Called once the phone has confirmed the code.
  final Future<void> Function(EmbyConnectPin pin) onConfirmed;
  final VoidCallback onUsePassword;

  /// What went wrong after the phone confirmed it.
  final String? error;

  const EmbyConnectCode({
    super.key,
    required this.createPin,
    required this.checkPin,
    required this.onConfirmed,
    required this.onUsePassword,
    this.error,
  });

  static const askEvery = Duration(seconds: 3);

  @override
  State<EmbyConnectCode> createState() => _EmbyConnectCodeState();
}

class _EmbyConnectCodeState extends State<EmbyConnectCode> {
  EmbyConnectPin? _pin;
  Timer? _timer;
  bool _failed = false;
  bool _signingIn = false;

  @override
  void initState() {
    super.initState();
    unawaited(_newPin());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _newPin() async {
    _timer?.cancel();
    setState(() {
      _pin = null;
      _failed = false;
    });
    try {
      final pin = await widget.createPin();
      if (!mounted) return;
      setState(() => _pin = pin);
      _askLater(pin);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _askLater(EmbyConnectPin pin) =>
      _timer = Timer(EmbyConnectCode.askEvery, () => unawaited(_ask(pin)));

  Future<void> _ask(EmbyConnectPin pin) async {
    EmbyConnectPinState state;
    try {
      state = await widget.checkPin(pin);
    } catch (_) {
      // A dropped connection usually clears up by the next time.
      state = EmbyConnectPinState.waiting;
    }
    if (!mounted || pin != _pin) return;
    switch (state) {
      case EmbyConnectPinState.waiting:
        _askLater(pin);
      case EmbyConnectPinState.expired:
        await _newPin();
      case EmbyConnectPinState.confirmed:
        setState(() => _signingIn = true);
        await widget.onConfirmed(pin);
        // Still here, so it didn't go through. A code only works once.
        if (!mounted) return;
        _signingIn = false;
        await _newPin();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final on = AppColorScheme.onBackground;
    final soft = on.withValues(alpha: 0.7);
    final error = _failed ? l10n.embyConnectNetworkError : widget.error;
    Widget line(String words) =>
        Text(words, style: TextStyle(color: soft, fontSize: 17, height: 1.45));
    return LoginBackdrop(
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppBrand(height: 46),
                const SizedBox(height: 26),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 400,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l10n.embyPinTitle,
                            style: TextStyle(
                              color: on,
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 14),
                          line(l10n.embyPinScan),
                          Text(
                            EmbyConnectPin.entryAddress,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              color: on,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 14),
                          line(l10n.embyPinType),
                          SizedBox(height: 72, child: _code(l10n)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 48),
                    const SignInQrCode(
                      data: EmbyConnectPin.entryUrl,
                      size: 210,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 26,
                  child: Text(
                    error ??
                        (_signingIn
                            ? l10n.connectingToServerEllipsis
                            : l10n.embyPinWaiting),
                    style: TextStyle(
                      color: error == null
                          ? soft
                          : AppColorScheme.statusRequested,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: 360,
                  child: GoldButton(
                    label: _failed ? l10n.tryAgain : l10n.embyPinUsePassword,
                    onPressed: _signingIn
                        ? null
                        : _failed
                        ? () => unawaited(_newPin())
                        : widget.onUsePassword,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _code(AppLocalizations l10n) {
    final pin = _pin;
    if (pin == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: _failed
            ? null
            : SizedBox.square(
                dimension: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: AppColorScheme.accent,
                ),
              ),
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        pin.code,
        textDirection: TextDirection.ltr,
        semanticsLabel: pin.code.split('').join(' '),
        style: TextStyle(
          color: AppColorScheme.accent,
          fontFamily: amberNumberFont,
          fontSize: 54,
          height: 1.1,
          fontWeight: FontWeight.w800,
          letterSpacing: 8,
        ),
      ),
    );
  }
}
