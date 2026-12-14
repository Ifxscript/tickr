import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'screens/app_shell.dart';
import 'state/tailpulse_store.dart';
import 'theme/tailpulse_theme.dart';
import 'widgets/tickr_splash_screen.dart';

void main() {
  runApp(const TailPulseApp());
}

class TailPulseApp extends StatefulWidget {
  const TailPulseApp({super.key, this.enableSplash = true});

  final bool enableSplash;

  @override
  State<TailPulseApp> createState() => _TailPulseAppState();
}

class _TailPulseAppState extends State<TailPulseApp> {
  late final TailPulseStore _store;
  late bool _booting;
  Timer? _bootTimer;

  @override
  void initState() {
    super.initState();
    _store = TailPulseStore();
    _booting = widget.enableSplash;
    if (_booting) {
      _bootTimer = Timer(const Duration(milliseconds: 650), () {
        if (mounted) setState(() => _booting = false);
      });
    }
  }

  @override
  void dispose() {
    _bootTimer?.cancel();
    _store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ShadApp.custom(
      themeMode: ThemeMode.system,
      theme: ShadThemeData(
        brightness: Brightness.light,
        colorScheme: const ShadZincColorScheme.light(),
      ),
      darkTheme: ShadThemeData(
        brightness: Brightness.dark,
        colorScheme: const ShadZincColorScheme.dark(),
      ),
      appBuilder: (context) {
        return MaterialApp(
          title: 'tickr — Solana Memecoin Predictions',
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.system,
          theme: TailPulseTheme.build(Brightness.light),
          darkTheme: TailPulseTheme.build(Brightness.dark),
          builder: (context, child) => ShadAppBuilder(child: child!),
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: _booting
                ? const TickrSplashScreen(key: ValueKey('splash'))
                : AppShell(key: const ValueKey('shell'), store: _store),
          ),
        );
      },
    );
  }
}
