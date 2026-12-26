// Inkseal: offline signature verification.
// Create a profile from 3 signatures, then check a new signature against them. Everything runs on the phone.
import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'model.dart';
import 'ui.dart';

void main() => runApp(const InksealApp());

final _model = SignatureModel.load(); // loaded once, on first use

class InksealApp extends StatelessWidget {
  const InksealApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: inksealTheme(Brightness.light),
      darkTheme: inksealTheme(Brightness.dark), // follows the phone's dark mode
      home: FutureBuilder<SignatureModel>(
        future: _model,
        builder: (context, snap) {
          if (snap.hasError) return Scaffold(body: Center(child: Text('Could not load the model: ${snap.error}')));
          if (!snap.hasData) return const _Splash();
          return HomeScreen(model: snap.data!);
        },
      ),
    );
  }
}

/// Shown for the moment the model takes to load.
class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: Palette.header),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Wordmark(size: 48),
              SizedBox(height: 8),
              Text(tagline, style: TextStyle(color: Color(0xC7FFFFFF), fontSize: 16)),
            ]),
          ),
        ),
      );
}
