// The signature model and the decision rules from Part 7 of the notebook.
// The encoder turns a preprocessed 160 x 320 image into 128 numbers (an embedding of length 1).
// Signatures of the same person have embeddings close together; the rules turn distances into decisions.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:tflite_flutter/tflite_flutter.dart';

import 'preprocess.dart' show outH, outW;

typedef Embedding = List<double>;

/// A new signature counts as a match only when its similarity is at least this percent.
const double matchPercent = 85;

double distance(Embedding a, Embedding b) {
  var sum = 0.0;
  for (var i = 0; i < a.length; i++) {
    sum += (a[i] - b[i]) * (a[i] - b[i]);
  }
  return math.sqrt(sum);
}

/// Distance -> similarity %. Exactly 50% at the threshold, higher = more similar.
double toPercent(double distance, double threshold, double scale) =>
    100 / (1 + math.exp((distance - threshold) / scale));

class VerifyResult {
  final double similarity; // percent
  final bool match;
  const VerifyResult(this.similarity, this.match);
}

class EnrollmentCheck {
  final List<double> scores; // percent, one per image
  final int leastSimilar; // index of the image with the lowest score
  final bool retake; // true if that image is too different and must be retaken
  const EnrollmentCheck(this.scores, this.leastSimilar, this.retake);
}

/// Values chosen on the validation writers in the notebook (assets/model/config.json).
class Rules {
  final double threshold, scale, pairThreshold, pairScale;
  const Rules(this.threshold, this.scale, this.pairThreshold, this.pairScale);

  factory Rules.fromConfig(Map<String, dynamic> config) => Rules(
        (config['verification']['threshold'] as num).toDouble(),
        (config['verification']['scale'] as num).toDouble(),
        (config['enrollment_check']['pair_threshold'] as num).toDouble(),
        (config['enrollment_check']['pair_scale'] as num).toDouble(),
      );

  /// The new signature against the 3 enrolled ones: mean distance, then similarity and match.
  /// A match requires a similarity of at least [matchPercent] (85%), not just the model's 50% point.
  VerifyResult verify(Embedding query, List<Embedding> enrolled) {
    final d = enrolled.map((e) => distance(query, e)).reduce((a, b) => a + b) / enrolled.length;
    final similarity = toPercent(d, threshold, scale);
    return VerifyResult(similarity, similarity >= matchPercent);
  }

  /// The 3 enrollment images: each one's mean distance to the other two, shown as a score.
  /// The lowest score is the least similar image; it must be retaken only if it is below 50%.
  EnrollmentCheck checkEnrollment(List<Embedding> three) {
    final scores = [
      for (var i = 0; i < 3; i++)
        toPercent(
          [for (var j = 0; j < 3; j++) if (j != i) distance(three[i], three[j])].reduce((a, b) => a + b) / 2,
          pairThreshold,
          pairScale,
        ),
    ];
    var least = 0;
    for (var i = 1; i < 3; i++) {
      if (scores[i] < scores[least]) least = i;
    }
    return EnrollmentCheck(scores, least, scores[least] < 50);
  }
}

class SignatureModel {
  final Interpreter _interpreter;
  final Rules rules;
  SignatureModel._(this._interpreter, this.rules);

  static Future<SignatureModel> load() async {
    final interpreter = await Interpreter.fromAsset('assets/model/signature_encoder.tflite');
    final config = jsonDecode(await rootBundle.loadString('assets/model/config.json')) as Map<String, dynamic>;
    return SignatureModel._(interpreter, Rules.fromConfig(config));
  }

  /// Preprocessed image (160 x 320 bytes, values 0..255) -> embedding.
  Embedding embed(Uint8List image) {
    final input = Float32List(outH * outW);
    for (var i = 0; i < input.length; i++) {
      input[i] = image[i].toDouble();
    }
    final output = [List<double>.filled(128, 0)];
    _interpreter.run(input.reshape([1, outH, outW, 1]), output);
    return output[0];
  }
}
