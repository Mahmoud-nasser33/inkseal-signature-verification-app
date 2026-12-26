// Signature preprocessing: a line-by-line port of Part 3 of the notebook
// (signature_verification_model.ipynb). The model only works if the phone produces the same
// 160 x 320 image as the notebook, so every step and value here mirrors the Python code.
// Values are the same as "preprocessing" in assets/model/config.json.
//
// Python does its pixel math in 32-bit floats (numpy float32). Float32List rounds every stored
// value to 32 bits, so the results match the notebook closely.
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

const int outH = 160, outW = 320; // model input: signatures are wide, so 1:2
const int workSide = 1024; // long side used while processing
const double minStrength = 0.12; // weakest ink contrast accepted (0 = paper, 1 = black)
const double lowFrac = 0.25; // pixels darker than 25% of the ink level may be ink...
const double highFrac = 0.55; // ...but a blob is kept only if some pixels reach 55%
const int minArea = 12, minStrong = 5; // smaller blobs are specks
const double maxRef = 0.45; // very dark marks must not raise the ink level above this
const double edgeFrac = 0.06; // border ignored when measuring the ink level
const int minSide = 60; // smallest accepted signature, in working pixels
const double margin = 0.06; // empty space around the cropped signature
const double minInk = 0.006; // a result with less ink than this is not usable

/// Result of preprocessing: [image] is 160 x 320 bytes (bright ink on black) when [status] is "ok".
class Processed {
  final Uint8List? image;
  final String status; // "ok", "no_signature", "too_small" or "unclear"
  const Processed(this.image, this.status);
  bool get ok => status == 'ok';
}

// Python's OpenCV ignores the image border in morphology by default; dartcv4 uses 0 instead,
// which would darken the edges. This value restores Python's behavior.
final _ignoreBorder = cv.Scalar.all(double.maxFinite);

/// Rounds like Python 3's round(): halves go to the even number.
int pyRound(double x) {
  final f = x.floorToDouble();
  final diff = x - f;
  if (diff == 0.5) return (f % 2 == 0 ? f : f + 1).toInt();
  return x.round();
}

/// Rounds to a 32-bit float, like numpy turning a Python float into float32 in a comparison.
double f32(double x) => (Float32List(1)..[0] = x)[0];

/// numpy.percentile with its default "linear" method.
double percentile(List<double> values, double q) {
  final v = Float64List.fromList(values)..sort();
  final pos = (v.length - 1) * q / 100;
  final lo = pos.floor();
  final hi = math.min(lo + 1, v.length - 1);
  final t = pos - lo;
  final a = v[lo], b = v[hi];
  return t >= 0.5 ? b - (b - a) * (1 - t) : a + (b - a) * t; // numpy's _lerp
}

/// Copies a Mat's pixels into Dart memory, so they stay valid after the Mat is freed.
Uint8List bytesOf(cv.Mat m) => Uint8List.fromList(m.data);

/// Decode a photo or scan to grayscale. OpenCV also applies the phone's rotation (EXIF) tag.
cv.Mat loadGray(Uint8List fileBytes) => cv.imdecode(fileBytes, cv.IMREAD_GRAYSCALE);

/// How much darker each pixel is than the paper around it (0 = paper, 1 = black).
/// The paper is estimated by erasing thin dark strokes (closing) and smoothing the rest.
Float32List paperContrast(cv.Mat gray) {
  final h = gray.rows, w = gray.cols;
  final small = cv.resize(gray, (math.max(1, w ~/ 4), math.max(1, h ~/ 4)), interpolation: cv.INTER_AREA);
  final kernel = cv.getStructuringElement(cv.MORPH_ELLIPSE, (15, 15));
  var paper = cv.morphologyEx(small, cv.MORPH_CLOSE, kernel, borderValue: _ignoreBorder);
  paper = cv.medianBlur(paper, 21);
  paper = cv.resize(paper, (w, h), interpolation: cv.INTER_LINEAR);
  final p = bytesOf(paper), g = bytesOf(gray);
  final contrast = Float32List(h * w);
  for (var i = 0; i < contrast.length; i++) {
    final c = (p[i] - g[i]) / math.max(p[i], 1);
    contrast[i] = c < 0 ? 0 : (c > 1 ? 1 : c);
  }
  return contrast;
}

/// Erase long straight lines that lie near the image border (scanner frames, paper edges).
Uint8List removeEdgeLines(Uint8List mask, int h, int w) {
  final bx = math.max(1, (0.08 * w).toInt()), by = math.max(1, (0.08 * h).toInt());
  final out = Uint8List.fromList(mask);
  final src = cv.Mat.fromList(h, w, cv.MatType.CV_8UC1, mask);
  // (line kernel rows, cols), (slack kernel rows, cols), vertical?
  final directions = [
    (math.max(3, (0.7 * h).toInt()), 1, 1, 11, true),
    (1, math.max(3, (0.7 * w).toInt()), 11, 1, false),
  ];
  for (final (lineRows, lineCols, slackRows, slackCols, vertical) in directions) {
    final widened = cv.dilate(src, cv.Mat.ones(slackRows, slackCols, cv.MatType.CV_8UC1),
        borderValue: _ignoreBorder); // tolerate slightly tilted lines
    var lines = cv.morphologyEx(widened, cv.MORPH_OPEN, cv.Mat.ones(lineRows, lineCols, cv.MatType.CV_8UC1),
        borderType: cv.BORDER_CONSTANT, borderValue: cv.Scalar.all(0));
    lines = cv.dilate(lines, cv.Mat.ones(5, 5, cv.MatType.CV_8UC1), borderValue: _ignoreBorder);
    final l = bytesOf(lines);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final inBorder = vertical ? (x < bx || x >= w - bx) : (y < by || y >= h - by);
        if (inBorder && l[y * w + x] > 0) out[y * w + x] = 0;
      }
    }
  }
  return out;
}

/// Keep connected blobs that are big enough and contain some strong ink.
/// Large dark regions touching the border (a shadow, the table) are dropped.
Uint8List inkMask(Float32List contrast, double ref, int h, int w) {
  final lowT = f32(lowFrac * ref), highT = f32(highFrac * ref);
  final low = Uint8List(h * w);
  for (var i = 0; i < low.length; i++) {
    low[i] = contrast[i] > lowT ? 1 : 0;
  }
  final labels = cv.Mat.empty(), stats = cv.Mat.empty(), centroids = cv.Mat.empty();
  final n = cv.connectedComponentsWithStats(cv.Mat.fromList(h, w, cv.MatType.CV_8UC1, low), labels, stats,
      centroids, 8, cv.MatType.CV_32S, cv.CCL_DEFAULT);
  final lab = Int32List.fromList(labels.data.buffer.asInt32List(0, h * w));
  final strong = List<int>.filled(n, 0);
  for (var i = 0; i < lab.length; i++) {
    if (contrast[i] > highT) strong[lab[i]]++;
  }
  final keep = List<bool>.filled(n, false);
  for (var i = 1; i < n; i++) { // label 0 is the background
    final x = stats.at<int>(i, 0), y = stats.at<int>(i, 1);
    final bw = stats.at<int>(i, 2), bh = stats.at<int>(i, 3), area = stats.at<int>(i, 4);
    final touchesBorder = x <= 0.02 * w || x + bw >= 0.98 * w || y <= 0.02 * h || y + bh >= 0.98 * h;
    final darkRegion = touchesBorder && area > 0.15 * w * h;
    keep[i] = area >= minArea && strong[i] >= minStrong && !darkRegion;
  }
  final mask = Uint8List(h * w);
  for (var i = 0; i < mask.length; i++) {
    mask[i] = keep[lab[i]] ? 1 : 0;
  }
  return mask;
}

/// Crop to the signature, center it on a black 1:2 canvas, resize to 160 x 320, normalize brightness.
Processed fitToCanvas(Uint8List ink, Uint8List mask, int h, int w) {
  var top = h, bottom = -1, left = w, right = -1;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (mask[y * w + x] != 0) {
        top = math.min(top, y);
        bottom = math.max(bottom, y);
        left = math.min(left, x);
        right = math.max(right, x);
      }
    }
  }
  final ch = bottom - top + 1, cw = right - left + 1;
  if (math.max(ch, cw) < minSide) return const Processed(null, 'too_small');
  final canvasH = (math.max(ch.toDouble(), cw * outH / outW) * (1 + 2 * margin)).ceil();
  final canvasW = canvasH * outW ~/ outH;
  final canvas = Uint8List(canvasH * canvasW);
  final oy = (canvasH - ch) ~/ 2, ox = (canvasW - cw) ~/ 2;
  for (var y = 0; y < ch; y++) {
    for (var x = 0; x < cw; x++) {
      canvas[(oy + y) * canvasW + ox + x] = ink[(top + y) * w + left + x];
    }
  }
  var mat = cv.Mat.fromList(canvasH, canvasW, cv.MatType.CV_8UC1, canvas);
  final k = (canvasW / outW / 2).toInt(); // thicken strokes in proportion to the shrinking
  if (k >= 1) {
    mat = cv.dilate(mat, cv.getStructuringElement(cv.MORPH_ELLIPSE, (2 * k + 1, 2 * k + 1)),
        borderValue: _ignoreBorder);
  }
  final small = bytesOf(cv.resize(mat, (outW, outH), interpolation: cv.INTER_AREA));
  final nonZero = [for (final v in small) if (v > 0) v.toDouble()];
  final peak = percentile(nonZero, 95);
  final gain = 255.0 / math.max(peak, 1.0);
  final out = Uint8List(outH * outW);
  var bright = 0;
  for (var i = 0; i < out.length; i++) {
    out[i] = (small[i] * gain).clamp(0, 255).toInt();
    if (out[i] > 60) bright++;
  }
  if (bright / out.length < minInk) return const Processed(null, 'unclear');
  return Processed(out, 'ok');
}

/// Runs [preprocess] on a background isolate so the screen stays responsive.
/// It must be a top-level function: a closure made inside a widget's method would also carry the widget,
/// which cannot be sent to another isolate (the call would fail and leave the screen waiting).
Future<Processed> preprocessInBackground(Uint8List fileBytes) => Isolate.run(() => preprocess(fileBytes));

/// Photo or scan file -> 160 x 320 image ready for the model.
Processed preprocess(Uint8List fileBytes) {
  final gray = loadGray(fileBytes);
  if (gray.isEmpty) return const Processed(null, 'unreadable');
  final h0 = gray.rows, w0 = gray.cols;
  final scale = workSide / math.max(h0, w0);
  var g = cv.resize(gray, (math.max(1, pyRound(w0 * scale)), math.max(1, pyRound(h0 * scale))),
      interpolation: scale < 1 ? cv.INTER_AREA : cv.INTER_LINEAR);
  g = cv.gaussianBlur(g, (3, 3), 0);
  final h = g.rows, w = g.cols;
  final contrast = paperContrast(g);

  // erase border lines first, so a dark frame cannot decide how dark "ink" is
  final candT = f32(lowFrac * minStrength);
  final candidates = Uint8List(h * w);
  for (var i = 0; i < candidates.length; i++) {
    candidates[i] = contrast[i] > candT ? 1 : 0;
  }
  final kept = removeEdgeLines(candidates, h, w);
  for (var i = 0; i < contrast.length; i++) {
    if (candidates[i] == 1 && kept[i] == 0) contrast[i] = 0;
  }

  final ey = (edgeFrac * h).toInt(), ex = (edgeFrac * w).toInt();
  final inner = <double>[
    for (var y = ey; y < h - ey; y++)
      for (var x = ex; x < w - ex; x++) contrast[y * w + x],
  ];
  final strength = percentile(inner, 99.9); // how dark the ink is
  if (strength < minStrength) return const Processed(null, 'no_signature');
  final mask = inkMask(contrast, math.min(strength, maxRef), h, w);
  if (!mask.contains(1)) return const Processed(null, 'no_signature');

  final s32 = f32(strength);
  final ink = Uint8List(h * w);
  final tmp = Float32List(1);
  for (var i = 0; i < ink.length; i++) {
    if (mask[i] == 0) continue;
    tmp[0] = contrast[i] / s32;
    tmp[0] = tmp[0].clamp(0, 1) * 255;
    ink[i] = tmp[0].toInt();
  }
  return fitToCanvas(ink, mask, h, w);
}
