import 'stream_resolution_result.dart';

/// Says what comes of a stream the server would have to convert, before it's
/// opened. [clientReason] is why this app itself turned the file down.
typedef ConversionReviewer =
    Future<ConversionVerdict> Function(
      dynamic item,
      StreamResolutionResult resolution,
      String? clientReason,
    );

sealed class ConversionVerdict {
  const ConversionVerdict();
}

/// It plays, converted.
class ConversionAccepted extends ConversionVerdict {
  const ConversionAccepted();
}

/// Nothing plays. The start fails with a `PlaybackRefusedException` whose
/// reason is `PlaybackRefusedException.turnedDownReason`.
class ConversionStopped extends ConversionVerdict {
  const ConversionStopped();
}

/// Another file of the same item plays instead.
class ConversionReplaced extends ConversionVerdict {
  final String mediaSourceId;

  const ConversionReplaced(this.mediaSourceId);
}
