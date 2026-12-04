import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'common.dart';
import 'photo/pick_io.dart'
    if (dart.library.js_interop) 'photo/pick_web.dart'
    if (dart.library.html) 'photo/pick_web.dart';
import 'photo/pick_result.dart';

/// Picks a picture and returns it as a data-URL.
///
/// The web build opens the native file chooser (with the prototype's
/// image-only / 1.2 MB rules). Native builds have no file chooser without a
/// plugin, so they fall back to pasting an image link.
Future<String?> choosePhoto(BuildContext context) async {
  final result = await pickImageFile();
  if (result.problem != null) {
    showAppToast(context, result.problem!);
    return null;
  }
  if (result.dataUrl != null) return _adjustPhoto(context, result.dataUrl!);
  if (kIsWeb) return null;

  final controller = TextEditingController();
  final url = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Add photo'),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(
          hintText: 'Paste an image link',
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(controller.text.trim()),
          child: const Text('Use photo'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (url == null || url.isEmpty) return null;
  return _adjustPhoto(context, url);
}

Future<String?> _adjustPhoto(BuildContext context, String source) async {
  final provider = photoProvider(source);
  if (provider == null) return source;
  final boundaryKey = GlobalKey();
  final transform = TransformationController();
  var zoom = 1.0;
  final adjusted = await showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Fit your picture'),
        content: SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Drag to reposition. Pinch or use the slider to zoom.'),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: SizedBox(
                    width: 270,
                    height: 270,
                    child: InteractiveViewer(
                      constrained: false,
                      transformationController: transform,
                      minScale: 1,
                      maxScale: 3,
                      boundaryMargin: EdgeInsets.zero,
                      child: Image(
                        image: provider,
                        width: 320,
                        height: 320,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  const Text('Zoom'),
                  Expanded(
                    child: Slider(
                      min: 1,
                      max: 3,
                      value: zoom,
                      onChanged: (value) {
                        setState(() => zoom = value);
                        transform.value = Matrix4.identity()..scale(value);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                final boundary = boundaryKey.currentContext!.findRenderObject()
                    as RenderRepaintBoundary;
                final image = await boundary.toImage(pixelRatio: 2);
                final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
                image.dispose();
                if (bytes == null) throw StateError('Could not export the crop.');
                Navigator.of(dialogContext).pop(
                  'data:image/png;base64,${base64Encode(bytes.buffer.asUint8List())}',
                );
              } catch (_) {
                Navigator.of(dialogContext).pop(source);
              }
            },
            child: const Text('Use picture'),
          ),
        ],
      ),
    ),
  );
  transform.dispose();
  return adjusted;
}

/// Dashed photo drop-zone used by the product, staff product, and request
/// forms (`.photo-drop`).
class PhotoField extends StatelessWidget {
  const PhotoField({
    super.key,
    required this.dataUrl,
    required this.onChanged,
    this.width = 132,
    this.height = 132,
    this.hint = 'Add photo',
  });

  final String dataUrl;
  final ValueChanged<String?> onChanged;
  final double width;
  final double height;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final provider = photoProvider(dataUrl);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            final picked = await choosePhoto(context);
            if (picked != null) onChanged(picked);
          },
          child: CustomPaint(
            painter: _DashedBorderPainter(),
            child: SizedBox(
              width: width,
              height: height,
              child: provider == null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          '＋',
                          style: TextStyle(
                            fontSize: 26,
                            color: Color(0xFFb9b0a4),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hint,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Color(0xFF8b8177),
                          ),
                        ),
                      ],
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image(
                        image: provider,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                        errorBuilder: (_, __, ___) => const Center(
                          child: Text(
                            '＋',
                            style: TextStyle(
                              fontSize: 26,
                              color: Color(0xFFb9b0a4),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
        if (provider != null) ...[
          const SizedBox(height: 8),
          AppButton(
            label: '↺ Reset photo',
            onPressed: () => onChanged(null),
          ),
        ],
      ],
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFd8cfc2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(12),
    );
    final path = Path()..addRRect(rrect);
    const dash = 6.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, distance + dash),
          paint,
        );
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
