import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'app_state.dart';
import 'i18n.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'widgets.dart';

/// 10.0.2.2 is the host PC as seen from the Android emulator.
const kDefaultBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://10.0.2.2:8000',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(
    DataWatchApp(
      state: AppState(
        api: ApiClient(baseUrl: kDefaultBaseUrl),
        prefs: prefs,
      ),
    ),
  );
}

class DataWatchApp extends StatefulWidget {
  const DataWatchApp({super.key, required this.state});
  final AppState state;

  @override
  State<DataWatchApp> createState() => _DataWatchAppState();
}

class _DataWatchAppState extends State<DataWatchApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final AppLifecycleListener _lifecycle;
  bool _wasSignedIn = false;

  @override
  void initState() {
    super.initState();
    _wasSignedIn = widget.state.isSignedIn;
    widget.state.addListener(_closeCasesOnSignOut);
    widget.state.socialBridge.listen((uri) {
      widget.state.completeSocialCallback(uri);
    });
    _lifecycle = AppLifecycleListener(
      onResume: widget.state.startPolling,
      onPause: widget.state.stopPolling,
    );
    widget.state.startPolling();
  }

  void _closeCasesOnSignOut() {
    final nowSignedIn = widget.state.isSignedIn;
    if (_wasSignedIn != nowSignedIn) {
      _wasSignedIn = nowSignedIn;
      _navigator.currentState?.popUntil((route) => route.isFirst);
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.state.removeListener(_closeCasesOnSignOut);
    widget.state.stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) => LangScope(
      lang: widget.state.lang,
      child: MaterialApp(
        title: 'DataWatch',
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigator,
        theme: buildTheme(brightness: Brightness.light),
        darkTheme: buildTheme(brightness: Brightness.dark),
        themeMode: widget.state.themeMode,
        home: _AuthGate(state: widget.state),
      ),
    ),
  );
}

class _AuthGate extends StatelessWidget {
  const _AuthGate({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) =>
        state.isSignedIn ? HomeShell(state: state) : LoginScreen(state: state),
  );
}
