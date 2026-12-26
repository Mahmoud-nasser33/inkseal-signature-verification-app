// One signature box: take a photo or pick an image, crop it to the signature, then it shows the
// cleaned-up (preprocessed) signature. Used 3 times on the enroll screen and once on the verify screen.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'preprocess.dart';
import 'ui.dart';

/// Every capture is cropped to the same 2:1 frame and standardized to this exact size,
/// so all signatures are the same shape and scale before preprocessing.
const int captureW = 1024, captureH = 512;

/// Decode the crop, center-crop it to the fixed 2:1 frame, and resize it to [captureW] x [captureH].
/// Returns the original bytes if the image cannot be decoded, so preprocessing can still try.
Future<Uint8List> standardizeCapture(Uint8List fileBytes) async {
  try {
    final codec = await ui.instantiateImageCodec(fileBytes);
    final frame = await codec.getNextFrame();
    final source = frame.image;
    const targetRatio = captureW / captureH;
    var sw = source.width.toDouble();
    var sh = source.height.toDouble();
    if (sw / sh > targetRatio) {
      sw = sh * targetRatio;
    } else {
      sh = sw / targetRatio;
    }
    final sourceRect = Rect.fromLTWH((source.width - sw) / 2, (source.height - sh) / 2, sw, sh);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      source,
      sourceRect,
      Rect.fromLTWH(0, 0, captureW.toDouble(), captureH.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final output = await recorder.endRecording().toImage(captureW, captureH);
    final data = await output.toByteData(format: ui.ImageByteFormat.png);
    source.dispose();
    output.dispose();
    if (data == null) return fileBytes;
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } catch (_) {
    return fileBytes;
  }
}

const statusMessages = {
  'no_signature': 'No signature found. Use plain white paper and good light.',
  'too_small': 'The signature is too small. Crop closer or move the camera closer.',
  'unclear': 'The signature is too faint. Use a darker pen.',
  'unreadable': 'This file could not be opened as an image.',
  'error': 'Something went wrong while reading this image. Try another photo.',
};

/// Preprocessed image (bright ink on black) -> PNG of dark ink on paper, to show on screen.
Uint8List toPng(Uint8List image) {
  final shown = Uint8List.fromList([for (final v in image) 255 - v]);
  return cv.imencode('.png', cv.Mat.fromList(outH, outW, cv.MatType.CV_8UC1, shown)).$2;
}

/// The crop screen, in Inkseal's colors. The 2:1 frame is locked and opens automatically,
/// so every capture comes out with the same shape (the image is then standardized to the same size).
final _cropSettings = AndroidUiSettings(
  toolbarTitle: 'Frame the signature',
  toolbarColor: Palette.navy,
  toolbarWidgetColor: Colors.white,
  statusBarLight: false,
  navBarLight: false,
  backgroundColor: Colors.black,
  activeControlsWidgetColor: Palette.gold,
  dimmedLayerColor: const Color(0xCC000000),
  cropFrameColor: Colors.white,
  cropGridColor: Colors.white24,
  showCropGrid: true,
  lockAspectRatio: true,
  freeStyleCropEnabled: false,
);

class SignatureSlot extends StatefulWidget {
  final String step; // shown in the round badge
  final String label;
  final void Function(Uint8List? image) onChanged; // the preprocessed image, or null if unusable
  final Widget? badge; // e.g. "Lowest"
  final Color? highlight; // border color
  const SignatureSlot(
      {super.key, required this.step, required this.label, required this.onChanged, this.badge, this.highlight});

  @override
  State<SignatureSlot> createState() => _SignatureSlotState();
}

class _SignatureSlotState extends State<SignatureSlot> {
  String? _photoPath; // the original photo, kept so the crop can be adjusted later
  Uint8List? _png;
  String? _error;
  bool _busy = false;

  Future<void> _pick(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source);
    if (file == null) return;
    final cropped = await _crop(file.path);
    if (cropped == null) return; // the user left the crop screen: keep what was there
    _photoPath = file.path;
    await _process(cropped);
  }

  Future<void> _adjustCrop() async {
    final cropped = await _crop(_photoPath!);
    if (cropped != null) await _process(cropped);
  }

  Future<Uint8List?> _crop(String path) async {
    final cropped = await ImageCropper().cropImage(
      sourcePath: path,
      aspectRatio: const CropAspectRatio(ratioX: 2, ratioY: 1), // same 2:1 frame for every capture
      maxWidth: captureW,
      maxHeight: captureH,
      compressFormat: ImageCompressFormat.png, // lossless, so the crop adds no JPEG blur
      compressQuality: 100,
      uiSettings: [_cropSettings],
    );
    return cropped?.readAsBytes();
  }

  Future<void> _process(Uint8List bytes) async {
    setState(() => _busy = true);
    Processed result;
    try {
      result = await preprocessInBackground(await standardizeCapture(bytes));
    } catch (e, stack) {
      debugPrint('signature: preprocessing failed: $e\n$stack');
      result = const Processed(null, 'error');
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _png = result.ok ? toPng(result.image!) : null;
      _error = result.ok ? null : statusMessages[result.status] ?? result.status;
    });
    widget.onChanged(result.image);
  }

  @override
  Widget build(BuildContext context) {
    final done = _png != null;
    final colors = context.colors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: widget.highlight ?? colors.outlineVariant.withValues(alpha: 0.5), width: widget.highlight == null ? 1 : 2.5),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          StepBadge(widget.step, done: done),
          const SizedBox(width: 12),
          Expanded(child: Text(widget.label, style: context.text.titleMedium)),
          if (widget.badge != null) widget.badge!,
        ]),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: outW / outH,
            child: Container(
              color: Palette.paper,
              alignment: Alignment.center,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: _busy
                    ? const CircularProgressIndicator(key: ValueKey('busy'))
                    : done
                        ? Image.memory(_png!, key: ValueKey(_png), fit: BoxFit.contain, gaplessPlayback: true)
                        : _Placeholder(key: ValueKey(_error), error: _error),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              onPressed: _busy ? null : () => _pick(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(done ? 'Retake' : 'Camera', overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : () => _pick(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Gallery', overflow: TextOverflow.ellipsis),
            ),
          ),
        ]),
        if (_photoPath != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _busy ? null : _adjustCrop,
              icon: const Icon(Icons.crop_rounded, size: 18),
              label: const Text('Adjust crop'),
            ),
          ),
      ]),
    );
  }
}

/// What the empty signature area shows: an invitation, or what went wrong.
class _Placeholder extends StatelessWidget {
  final String? error;
  const _Placeholder({super.key, this.error});

  @override
  Widget build(BuildContext context) {
    // this sits on the light paper in both themes, so it always uses the light-theme colors
    final color = error == null ? const Color(0xFF5B5E72) : Signals.light.bad;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(error == null ? Icons.draw_outlined : Icons.error_outline_rounded, size: 34, color: color),
        const SizedBox(height: 8),
        Text(error ?? 'Add a photo. Every capture is cropped to the same 2:1 frame.',
            textAlign: TextAlign.center, style: context.text.bodyMedium!.copyWith(color: color)),
      ]),
    );
  }
}
