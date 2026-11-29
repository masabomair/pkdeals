import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'account.dart';

/// Anonymous usage counts (Firebase Analytics → Events): which features
/// people use, never what they typed or who they are.
class Track {
  static void event(String name, [Map<String, Object>? params]) {
    if (!Account.i.ready) return;
    FirebaseAnalytics.instance
        .logEvent(name: name, parameters: params)
        .catchError((Object e) => debugPrint('analytics: $e'));
  }
}

/// Crash and error reports: the app's own errors are caught and saved to
/// Firestore `errors` (read them in Firebase console → Firestore). At most a
/// few per session, each different message once, so a loop can't flood it.
class Crashes {
  static final _seen = <String>{};
  static String _version = '';

  static Future<void> init() async {
    try {
      final p = await PackageInfo.fromPlatform();
      _version = '${p.version} (${p.buildNumber})';
    } catch (_) {}
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      report(details.exception, details.stack);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      report(error, stack);
      return true; // handled: keep the app running
    };
  }

  static void report(Object error, StackTrace? stack) {
    final message = error.toString();
    if (_seen.length >= 5 || !_seen.add(message)) return;
    debugPrint('error: $message');
    if (!Account.i.ready) return;
    FirebaseFirestore.instance
        .collection('errors')
        .add({
          'message': message.length > 500 ? message.substring(0, 500) : message,
          'stack': (stack?.toString() ?? '').split('\n').take(25).join('\n'),
          'version': _version,
          'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
          'createdAt': FieldValue.serverTimestamp(),
        })
        .catchError((Object e) {
          debugPrint('error report failed: $e');
          return FirebaseFirestore.instance.collection('errors').doc();
        });
  }
}

/// Adds Sale Mela's tag to a brand's link, so the brand can see in its own
/// analytics how many visitors and orders came from us.
String tagged(String url, {String medium = 'app'}) {
  final u = Uri.tryParse(url);
  if (u == null || !u.hasScheme) return url;
  return u
      .replace(
        queryParameters: {
          ...u.queryParameters,
          'utm_source': 'salemela',
          'utm_medium': medium,
          'utm_campaign': 'deals',
        },
      )
      .toString();
}
