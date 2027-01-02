import 'package:flutter/services.dart';

/// Bridges Flutter to Android's browser launcher and `datawatch://auth` deep link.
class SocialAuthBridge {
  SocialAuthBridge({
    Future<bool> Function(String url)? openBrowserFn,
  }) : _openBrowser = openBrowserFn;

  static const _channel = MethodChannel('vn.a05.datawatch/social_auth');
  static const callbackUri = 'datawatch://auth';

  final Future<bool> Function(String url)? _openBrowser;

  Future<bool> openBrowser(String url) async {
    if (_openBrowser != null) return _openBrowser(url);
    try {
      final ok = await _channel.invokeMethod<bool>('openBrowser', {'url': url});
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  void listen(void Function(Uri uri) onCallback) {
    if (_openBrowser != null) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onAuthCallback' && call.arguments is String) {
        final uri = Uri.tryParse(call.arguments as String);
        if (uri != null) onCallback(uri);
      }
    });
    _consumePending(onCallback);
  }

  Future<void> _consumePending(void Function(Uri uri) onCallback) async {
    try {
      final raw = await _channel.invokeMethod<String>('consumePendingCallback');
      if (raw != null && raw.isNotEmpty) {
        final uri = Uri.tryParse(raw);
        if (uri != null) onCallback(uri);
      }
    } on MissingPluginException {
      // No native platform channel in unit/widget tests.
    } on PlatformException {
      // Ignore transient platform errors at cold start.
    }
  }
}
