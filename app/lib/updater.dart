import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui.dart';

/// Updates for the APK version of the app (android/.../Updater.kt does the
/// work). Most arrive on their own; this asks for a tap when Android needs
/// one. Does nothing on the web and in the Google Play version.
class Updater {
  static const _channel = MethodChannel('salemela/updater');

  static Future<void> check(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final u = await _channel.invokeMapMethod<String, dynamic>('check');
      if (u == null || u['auto'] == true) return;
      // "Later" means not again today for this version
      final prefs = await SharedPreferences.getInstance();
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final key = '${u['version']} $today';
      if (prefs.getString('update_later') == key || !context.mounted) return;
      final done = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: RC.of(context).bg,
        builder: (_) => UpdateSheet(
          version: '${u['version']}',
          megabytes: ((u['size'] as num) / 1e6).round(),
          ready: u['ready'] == true,
          channel: _channel,
        ),
      );
      if (done != true) await prefs.setString('update_later', key);
    } catch (_) {
      // no network, or not an Android build with updates: try next time
    }
  }
}

class UpdateSheet extends StatefulWidget {
  final String version;
  final int megabytes;
  final bool ready; // already downloaded
  final MethodChannel channel;
  const UpdateSheet({
    super.key,
    required this.version,
    required this.megabytes,
    required this.ready,
    required this.channel,
  });
  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<UpdateSheet> {
  bool _busy = false;
  int _percent = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.channel.setMethodCallHandler((c) async {
      if (c.method == 'progress' && mounted) {
        setState(() => _percent = c.arguments as int);
      }
    });
  }

  @override
  void dispose() {
    widget.channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _update() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.channel.invokeMethod('install');
      if (mounted) Navigator.pop(context, true); // Android takes over
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'The download stopped. Check your internet and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sale Mela ${widget.version} is out',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: r.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _error ??
                  (widget.ready
                      ? 'It\'s already downloaded.'
                      : 'The download is ${widget.megabytes} MB.'),
              style: TextStyle(
                color: _error == null ? r.muted : r.pink,
                fontSize: 13.5,
              ),
            ),
            const SizedBox(height: 18),
            if (_busy && _percent > 0 && _percent < 100) ...[
              LinearProgressIndicator(value: _percent / 100, color: r.pink),
              const SizedBox(height: 14),
            ],
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: r.pink,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _busy ? null : _update,
              child: Text(
                !_busy
                    ? 'Update now'
                    : _percent > 0 && _percent < 100
                    ? 'Downloading $_percent%'
                    : 'Getting it ready…',
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('Later', style: TextStyle(color: r.muted)),
            ),
          ],
        ),
      ),
    );
  }
}
