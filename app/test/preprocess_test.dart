// Checks the Dart preprocessing against the notebook: every raw test image must give (almost) the same
// 160 x 320 image as the *_processed.png the notebook saved next to it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:signature_app/preprocess.dart';

void main() {
  final cases = Directory('test/test_cases').listSync().whereType<Directory>();
  for (final dir in cases) {
    for (final raw in dir.listSync().whereType<File>()) {
      final name = raw.uri.pathSegments.last;
      if (name.contains('_processed') || name.endsWith('.json')) continue;
      test('${dir.uri.pathSegments[dir.uri.pathSegments.length - 2]}/$name', () {
        final result = preprocess(raw.readAsBytesSync());
        expect(result.status, 'ok');
        final stem = name.substring(0, name.lastIndexOf('.'));
        final expected = bytesOf(cv.imread('${dir.path}/${stem}_processed.png', flags: cv.IMREAD_GRAYSCALE));
        expect(result.image!.length, expected.length);
        var sumDiff = 0, maxDiff = 0, inkDiff = 0;
        for (var i = 0; i < expected.length; i++) {
          final d = (result.image![i] - expected[i]).abs();
          sumDiff += d;
          if (d > maxDiff) maxDiff = d;
          if ((result.image![i] > 60) != (expected[i] > 60)) inkDiff++;
        }
        final meanDiff = sumDiff / expected.length;
        // ignore: avoid_print
        print('$name: mean diff ${meanDiff.toStringAsFixed(3)}, max diff $maxDiff, ink pixels that differ $inkDiff');
        expect(meanDiff, lessThan(1.0), reason: 'average pixel difference (0..255)');
        expect(inkDiff / expected.length, lessThan(0.005), reason: 'share of pixels whose ink/no-ink differs');
      });
    }
  }
}
