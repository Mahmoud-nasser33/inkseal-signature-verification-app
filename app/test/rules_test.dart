// Checks the decision rules against the notebook: using the notebook's own embeddings from the
// exported test cases, the app must give the same enrollment scores, similarity % and match/no match.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:signature_app/model.dart';

void main() {
  final config = jsonDecode(File('assets/model/config.json').readAsStringSync()) as Map<String, dynamic>;
  final rules = Rules.fromConfig(config);

  for (final file in Directory('test/test_cases').listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('expected.json')) continue;
    final expected = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final images = expected['images'] as List;
    final emb = {
      for (final i in images) i['image'] as String: [for (final v in i['embedding'] as List) (v as num).toDouble()],
    };
    final enrolled = [for (final i in images.take(3)) emb[i['image']]!];

    test('${file.parent.uri.pathSegments.reversed.elementAt(1)}: enrollment scores', () {
      final check = rules.checkEnrollment(enrolled);
      final want = expected['enrollment'] as Map<String, dynamic>;
      final wantScores = [for (final s in want['scores_percent'] as List) (s as num).toDouble()];
      for (var i = 0; i < 3; i++) {
        expect(check.scores[i], closeTo(wantScores[i], 0.1)); // the notebook rounds to 0.1
      }
      expect(images[check.leastSimilar]['image'], want['least_similar']);
      expect(check.retake, want['retake']);
    });

    test('${file.parent.uri.pathSegments.reversed.elementAt(1)}: verification', () {
      for (final entry in (expected['checks'] as Map<String, dynamic>).entries) {
        final result = rules.verify(emb[entry.key]!, enrolled);
        final want = entry.value as Map<String, dynamic>;
        expect(result.similarity, closeTo((want['similarity_percent'] as num).toDouble(), 0.01));
        expect(result.match, want['match']);
      }
    });
  }

  test('retake is asked only when the least similar image is below 50%', () {
    final a = List<double>.filled(128, 0)..[0] = 1;
    final b = List<double>.filled(128, 0)..[1] = 1; // far from a: distance sqrt(2)
    expect(rules.checkEnrollment([a, a, a]).retake, isFalse);
    final odd = rules.checkEnrollment([a, a, b]);
    expect(odd.leastSimilar, 2);
    expect(odd.retake, isTrue);
  });
}
