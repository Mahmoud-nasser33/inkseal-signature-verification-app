// Enrollment: the user gives 3 signatures. The app compares them: each gets a score (how similar it is
// to the other two), the lowest one is marked, and it must be retaken only if it is too different (below 50%).
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'signature_slot.dart';
import 'storage.dart';
import 'ui.dart';

class EnrollScreen extends StatefulWidget {
  final SignatureModel model;
  final List<Person> people;
  const EnrollScreen({super.key, required this.model, required this.people});

  @override
  State<EnrollScreen> createState() => _EnrollScreenState();
}

class _EnrollScreenState extends State<EnrollScreen> {
  final _name = TextEditingController();
  final _embeddings = List<Embedding?>.filled(3, null);
  EnrollmentCheck? _check; // set once all 3 images are usable
  bool _saving = false;

  void _onImage(int i, Uint8List? image) {
    setState(() {
      _embeddings[i] = image == null ? null : widget.model.embed(image);
      _check = _embeddings.every((e) => e != null)
          ? widget.model.rules.checkEnrollment(_embeddings.cast<Embedding>())
          : null;
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (widget.people.any((p) => p.name.toLowerCase() == name.toLowerCase())) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$name already has a profile. Use a different name.')));
      return;
    }
    setState(() => _saving = true);
    await PeopleStore.save([...widget.people, Person(name, _embeddings.cast<Embedding>(), DateTime.now())]);
    if (mounted) Navigator.pop(context, name);
  }

  Widget? _badge(int i) {
    final check = _check;
    if (check == null || i != check.leastSimilar) return null;
    final s = context.signals;
    return check.retake
        ? Pill('Retake', color: s.bad, icon: Icons.refresh_rounded)
        : Pill('Lowest', color: s.lowestText, icon: Icons.arrow_downward_rounded);
  }

  Color? _highlight(int i) {
    final check = _check;
    if (check == null || i != check.leastSimilar) return null;
    return check.retake ? context.signals.bad : context.signals.lowest;
  }

  /// What still blocks saving, or null if the user can save.
  String? _missing() {
    if (_name.text.trim().isEmpty) return 'Enter a name';
    final added = _embeddings.where((e) => e != null).length;
    if (added < 3) return 'Add ${3 - added} more signature${added == 2 ? '' : 's'}';
    if (_check!.retake) return 'Retake signature ${_check!.leastSimilar + 1}';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final missing = _missing();
    return Scaffold(
      body: SingleChildScrollView(
        // a Column keeps every signature box alive while scrolling
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const InkHeader(
            showBack: true,
            title: Text('New profile'),
            subtitle: 'Sign three times on plain white paper, then add a photo of each.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(labelText: 'Full name', prefixIcon: Icon(Icons.person_outline_rounded)),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < 3; i++)
                SignatureSlot(
                  step: '${i + 1}',
                  label: 'Signature ${i + 1}',
                  onChanged: (image) => _onImage(i, image),
                  badge: _badge(i),
                  highlight: _highlight(i),
                ),
              AnimatedSize(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                child: _check == null ? const SizedBox(width: double.infinity) : _ComparisonCard(check: _check!),
              ),
            ]),
          ),
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.icon(
              onPressed: missing == null && !_saving ? _save : null,
              icon: _saving
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Icon(missing == null ? Icons.verified_rounded : Icons.info_outline_rounded),
              label: Text(missing ?? 'Save profile for ${_name.text.trim()}', overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows how similar each signature is to the other two, and which one is the lowest.
class _ComparisonCard extends StatelessWidget {
  final EnrollmentCheck check;
  const _ComparisonCard({required this.check});

  @override
  Widget build(BuildContext context) {
    final s = context.signals;
    final least = check.leastSimilar;
    final ok = !check.retake;
    final verdict = ok ? s.good : s.bad;
    return Card(
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Comparison', style: context.text.headlineSmall),
          const SizedBox(height: 4),
          Text('How similar each signature is to the other two.',
              style: context.text.bodyMedium!.copyWith(color: context.colors.onSurfaceVariant)),
          const SizedBox(height: 22),
          Wrap(
            alignment: WrapAlignment.spaceAround,
            spacing: 18,
            runSpacing: 18,
            children: [
              for (var i = 0; i < 3; i++)
                Column(children: [
                  ScoreRing(
                    percent: check.scores[i],
                    size: 78,
                    stroke: 7,
                    color: i != least ? s.good : (ok ? s.lowest : s.bad),
                  ),
                  const SizedBox(height: 10),
                  Text('Signature ${i + 1}', style: context.text.labelLarge),
                  SizedBox(
                    height: 22,
                    child: i == least
                        ? Text('lowest',
                            style: context.text.labelMedium!.copyWith(color: ok ? s.lowestText : s.bad))
                        : null,
                  ),
                ]),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: verdict.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded, color: verdict),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  ok
                      ? 'The three signatures are consistent. Signature ${least + 1} is the least similar, but close enough.'
                      : 'Signature ${least + 1} is too different from the other two. Retake it with your usual signature.',
                  style: context.text.bodyMedium,
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
