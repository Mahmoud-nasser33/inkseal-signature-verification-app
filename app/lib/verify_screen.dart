// Verification: a new signature is compared with the person's 3 enrolled signatures.
import 'package:material_ui/material_ui.dart';

import 'model.dart';
import 'signature_slot.dart';
import 'storage.dart';
import 'ui.dart';

class VerifyScreen extends StatefulWidget {
  final SignatureModel model;
  final Person person;
  const VerifyScreen({super.key, required this.model, required this.person});

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  VerifyResult? _result;

  @override
  Widget build(BuildContext context) {
    final name = widget.person.name;
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkHeader(showBack: true, title: Text(name), subtitle: 'Add a signature to check it against $name\'s profile.'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SignatureSlot(
                step: '4',
                label: 'Signature to check',
                onChanged: (image) => setState(() => _result = image == null
                    ? null
                    : widget.model.rules.verify(widget.model.embed(image), widget.person.embeddings)),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(anim), child: child),
                ),
                child: _result == null ? const SizedBox(width: double.infinity) : _Verdict(result: _result!, name: name),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Verdict extends StatelessWidget {
  final VerifyResult result;
  final String name;
  const _Verdict({required this.result, required this.name});

  @override
  Widget build(BuildContext context) {
    final color = result.match ? context.signals.good : context.signals.bad;
    return Card(
      key: ValueKey(result.similarity),
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 22),
        child: Column(children: [
          ScoreRing(percent: result.similarity, color: color, size: 176, stroke: 14),
          const SizedBox(height: 8),
          Text('similarity', style: context.text.labelLarge!.copyWith(color: context.colors.onSurfaceVariant)),
          const SizedBox(height: 22),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(result.match ? Icons.verified_rounded : Icons.gpp_bad_rounded, color: color, size: 30),
            const SizedBox(width: 10),
            Flexible(
              child: Text(result.match ? 'Matches $name' : 'Does not match $name',
                  style: context.text.headlineSmall!.copyWith(color: color)),
            ),
          ]),
          const SizedBox(height: 10),
          Text(
            result.match
                ? 'This signature is consistent with the three in the profile.'
                : 'This signature looks different from the three in the profile. It may be someone else\'s.',
            textAlign: TextAlign.center,
            style: context.text.bodyMedium!.copyWith(color: context.colors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Text('${matchPercent.toStringAsFixed(0)}% or higher counts as a match.',
              style: context.text.labelSmall!.copyWith(color: context.colors.onSurfaceVariant)),
        ]),
      ),
    );
  }
}
