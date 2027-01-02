import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Paints [image] blurred, drawing the blur once when the source loads.
///
/// An ImageFiltered blur runs on the GPU every time its layer is drawn, so a
/// full-screen backdrop under a crossfade or a scrolling row pays for it on
/// every frame. Baked, the backdrop is a plain image, and a fade over it can
/// apply its opacity straight to the image draw.
class BakedBlurImage extends StatefulWidget {
  const BakedBlurImage({
    super.key,
    required this.image,
    required this.sigma,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.over,
  });

  final ImageProvider image;

  /// In logical pixels of the painted box, the unit an ImageFiltered around
  /// the image would use.
  final double sigma;

  final BoxFit fit;
  final Alignment alignment;

  /// Colors to lay over and under the picture once it's blurred, and bake with
  /// it, so that a page doesn't paint the whole screen once for each of them.
  final BakedColors? over;

  @override
  State<BakedBlurImage> createState() => _BakedBlurImageState();
}

/// What goes into a [BakedBlurImage] with its picture: [under] behind it, which
/// makes it solid, and [over] on top from the head to the foot.
@immutable
class BakedColors {
  final Color under;
  final Gradient over;

  const BakedColors({required this.under, required this.over});

  @override
  bool operator ==(Object other) =>
      other is BakedColors && other.under == under && other.over == over;

  @override
  int get hashCode => Object.hash(under, over);
}

class _BakedBlurImageState extends State<BakedBlurImage> {
  // The blur the bake shrinks to, in its own pixels. On the web toImageSync
  // reads every baked pixel back from the GPU, and a large bake stalls a frame
  // each time the backdrop changes, so it stays as small as it can. Elsewhere
  // a bake that small shows its pixels once it's stretched over a TV screen.
  static const _bakedSigma = kIsWeb ? 2.0 : 8.0;

  // A failed load paints nothing.
  late final _listener = ImageStreamListener(_onImage, onError: (_, _) {});
  ImageStream? _stream;
  ImageInfo? _source;
  ui.Image? _baked;
  Size? _bakedSize;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(BakedBlurImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.image != oldWidget.image) _resolve();
    if (widget.sigma != oldWidget.sigma ||
        widget.fit != oldWidget.fit ||
        widget.over != oldWidget.over) {
      _bakedSize = null;
    }
  }

  void _resolve() {
    final stream = widget.image.resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _onImage(ImageInfo info, bool _) {
    setState(() {
      _source?.dispose();
      _source = info;
      _bakedSize = null;
    });
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _source?.dispose();
    _baked?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final source = _source;
        if (source != null &&
            size != _bakedSize &&
            size.isFinite &&
            !size.isEmpty) {
          _baked?.dispose();
          _baked = _bake(source.image, size);
          _bakedSize = size;
        }
        return RawImage(
          image: _baked,
          fit: widget.fit,
          alignment: widget.alignment,
        );
      },
    );
  }

  ui.Image _bake(ui.Image source, Size box) {
    final fitted = applyBoxFit(
      widget.fit,
      Size(source.width.toDouble(), source.height.toDouble()),
      box,
    );
    // The blur runs on the decoded pixels, which are scaled up or down to
    // the box, so the sigma follows that scale.
    final sigma = widget.sigma * fitted.source.width / fitted.destination.width;
    // Blurred, the image has no detail finer than its sigma, so the bake
    // shrinks with it.
    final shrink = math.min(1.0, _bakedSigma / sigma);
    final width = math.max(1, (source.width * shrink).round());
    final height = math.max(1, (source.height * shrink).round());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final whole = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    final colors = widget.over;
    if (colors != null) canvas.drawRect(whole, Paint()..color = colors.under);
    canvas.drawImageRect(
      source,
      Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
      whole,
      Paint()
        // Averages the pixels it shrinks away instead of skipping them.
        ..filterQuality = FilterQuality.medium
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: sigma * shrink,
          sigmaY: sigma * shrink,
          tileMode: TileMode.decal,
        ),
    );
    if (colors != null) {
      // Over the part of the picture that is seen, where the rest is cut off.
      final seen = widget.alignment.inscribe(
        Size(
          fitted.source.width * width / source.width,
          fitted.source.height * height / source.height,
        ),
        whole,
      );
      canvas.drawRect(whole, Paint()..shader = colors.over.createShader(seen));
    }
    final picture = recorder.endRecording();
    final baked = picture.toImageSync(width, height);
    picture.dispose();
    return baked;
  }
}
