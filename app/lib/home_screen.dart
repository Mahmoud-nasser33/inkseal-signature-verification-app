// Home: the signature profiles saved on this phone. Tap one to verify a signature, or create a new one.
import 'package:material_ui/material_ui.dart';

import 'enroll_screen.dart';
import 'model.dart';
import 'storage.dart';
import 'ui.dart';
import 'verify_screen.dart';

class HomeScreen extends StatefulWidget {
  final SignatureModel model;
  const HomeScreen({super.key, required this.model});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Person> _people = [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final people = await PeopleStore.load();
    if (mounted) setState(() => _people = people);
  }

  Future<void> _enroll() async {
    final name = await Navigator.push<String>(
        context, MaterialPageRoute(builder: (_) => EnrollScreen(model: widget.model, people: _people)));
    if (name == null) return;
    await _reload();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Profile saved for $name.')));
    }
  }

  void _verify(Person p) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => VerifyScreen(model: widget.model, person: p)));

  Future<void> _delete(Person person) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.delete_outline_rounded),
        title: Text('Delete ${person.name}?'),
        content: const Text('Their signature profile will be removed from this phone. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.signals.bad),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await PeopleStore.save(_people.where((p) => p != person).toList());
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkHeader(
          title: const Wordmark(),
          subtitle: '$tagline Works fully offline.',
        ),
        Expanded(child: _people.isEmpty ? _EmptyState(onCreate: _enroll) : _list()),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _enroll,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New profile'),
      ),
    );
  }

  Widget _list() => ListView(padding: const EdgeInsets.fromLTRB(16, 22, 16, 104), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text('Profiles', style: context.text.headlineSmall),
        ),
        for (final p in _people)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
              leading: _Monogram(p.name),
              title: Text(p.name, style: context.text.titleMedium),
              subtitle: Text('3 signatures · ${_date(p.enrolledAt)}', maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    tooltip: 'Delete ${p.name}',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => _delete(p)),
                Icon(Icons.chevron_right_rounded, color: context.colors.onSurfaceVariant),
              ]),
              onTap: () => _verify(p),
            ),
          ),
      ]);

  static String _date(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final l = d.toLocal();
    return '${l.day} ${months[l.month - 1]} ${l.year}';
  }
}

/// The first letter of the name in the brand serif, on the ink gradient.
class _Monogram extends StatelessWidget {
  final String name;
  const _Monogram(this.name);

  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: const BoxDecoration(gradient: Palette.header, shape: BoxShape.circle),
        child: Text(name.characters.first.toUpperCase(),
            style: brand(const TextStyle(color: Colors.white, fontSize: 22), italic: true)),
      );
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onCreate;
  const _EmptyState({required this.onCreate});

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 32, 32, 96),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 112,
              height: 112,
              decoration: const BoxDecoration(gradient: Palette.header, shape: BoxShape.circle),
              child: const Icon(Icons.draw_outlined, size: 52, color: Colors.white),
            ),
            const SizedBox(height: 24),
            Text('Start with a profile', style: context.text.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Text(
              'Add three signatures of one person. After that, any new signature can be checked against them.',
              textAlign: TextAlign.center,
              style: context.text.bodyLarge!.copyWith(color: context.colors.onSurfaceVariant),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 230,
              child: FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create a profile'),
              ),
            ),
          ]),
        ),
      );
}
