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
  late final _TickrRouterDelegate _routerDelegate;
  final _TickrRouteParser _routeParser = _TickrRouteParser();
  late bool _booting;
  Timer? _bootTimer;

  @override
  void initState() {
    super.initState();
    _store = TailPulseStore();
    _booting = widget.enableSplash;
    _routerDelegate = _TickrRouterDelegate(
      store: _store,
      isBooting: () => _booting,
    );
    if (_booting) {
      _bootTimer = Timer(const Duration(milliseconds: 650), () {
        if (mounted) {
          setState(() => _booting = false);
          _routerDelegate.refresh();
        }
      });
    }
  }

  @override
  void dispose() {
    _bootTimer?.cancel();
    _routerDelegate.dispose();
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
        return MaterialApp.router(
          title: 'tickr — Solana Memecoin Predictions',
          debugShowCheckedModeBanner: false,
          themeMode: ThemeMode.system,
          theme: TailPulseTheme.build(Brightness.light),
          darkTheme: TailPulseTheme.build(Brightness.dark),
          builder: (context, child) => ShadAppBuilder(child: child!),
          routeInformationParser: _routeParser,
          routerDelegate: _routerDelegate,
        );
      },
    );
  }
}

class _TickrRouteParser extends RouteInformationParser<String> {
  @override
  Future<String> parseRouteInformation(RouteInformation routeInformation) async {
    final loc = routeInformation.uri.toString();
    if (loc.isEmpty || loc == '/') return '/home';
    return loc.startsWith('/') ? loc : '/$loc';
  }

  @override
  RouteInformation? restoreRouteInformation(String configuration) {
    final norm = configuration.isEmpty ? '/home' : configuration;
    return RouteInformation(uri: Uri.parse(norm));
  }
}

class _TickrRouterDelegate extends RouterDelegate<String>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<String> {
  _TickrRouterDelegate({
    required this.store,
    required this.isBooting,
  });

  final TailPulseStore store;
  final bool Function() isBooting;

  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  String _currentPath = '/home';
  final List<String> _history = ['/home'];

  @override
  String get currentConfiguration => _currentPath;

  void refresh() => notifyListeners();

  /// Called by AppShell when the user navigates to a new tab, category, market, or profile.
  void navigateTo(String path) {
    final norm = path.startsWith('/') ? path : '/$path';
    if (_currentPath == norm) return;
    _currentPath = norm;
    _history.add(norm);
    if (_history.length > 50) _history.removeAt(0);
    notifyListeners();
  }

  /// Called by in-app Back arrows (Arena, Trader Profile, How It Works).
  void goBack() {
    if (_history.length > 1) {
      _history.removeLast();
      _currentPath = _history.last;
      notifyListeners();
      return;
    }
    if (_currentPath != '/home') {
      _currentPath = '/home';
      _history
        ..clear()
        ..add('/home');
      notifyListeners();
    }
  }

  /// Called by Flutter Web's MultiEntryBrowserHistory on browser Back / Forward / direct URL.
  @override
  Future<void> setNewRoutePath(String configuration) async {
    final norm = (configuration.isEmpty || configuration == '/') ? '/home' : configuration;
    if (_currentPath == norm) return;
    _currentPath = norm;
    if (_history.length > 1 && _history[_history.length - 2] == norm) {
      _history.removeLast();
    } else if (_history.isEmpty || _history.last != norm) {
      _history.add(norm);
      if (_history.length > 50) _history.removeAt(0);
    }
    notifyListeners();
  }

  @override
  Future<bool> popRoute() async {
    final nav = navigatorKey.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return true;
    }
    if (_history.length > 1) {
      goBack();
      return true;
    }
    if (_currentPath != '/home') {
      goBack();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navigatorKey,
      pages: [
        MaterialPage<void>(
          key: const ValueKey('tickr-root'),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: isBooting()
                ? const TickrSplashScreen(key: ValueKey('splash'))
                : AppShell(
                    key: const ValueKey('shell'),
                    store: store,
                    routePath: _currentPath,
                    onRouteChanged: navigateTo,
                    onNavigateBack: goBack,
                  ),
          ),
        ),
      ],
      onDidRemovePage: (_) {},
    );
  }
}
