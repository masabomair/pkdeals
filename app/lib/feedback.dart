import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'account.dart';
import 'analytics.dart';
import 'report.dart' show contactEmail;
import 'ui.dart';

/// "Send feedback" from Profile: 1–5 stars and a comment, saved to Firestore
/// `feedback` (read them in Firebase console → Firestore). Without Firebase
/// it opens an email instead.
Future<void> showFeedback(BuildContext context) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _FeedbackSheet(),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Thank you! Your feedback helps a lot.')),
    );
  }
}

class _FeedbackSheet extends StatefulWidget {
  const _FeedbackSheet();
  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  int _stars = 0;
  final _text = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    var version = '';
    try {
      final p = await PackageInfo.fromPlatform();
      version = '${p.version} (${p.buildNumber})';
    } catch (_) {}
    if (!Account.i.ready) {
      await launchUrl(
        Uri(
          scheme: 'mailto',
          path: contactEmail,
          query:
              'subject=${Uri.encodeComponent('Sale Mela feedback ($_stars/5)')}'
              '&body=${Uri.encodeComponent(_text.text.trim())}',
        ),
      );
      if (mounted) Navigator.pop(context, false);
      return;
    }
    try {
      await FirebaseFirestore.instance
          .collection('feedback')
          .add({
            'stars': _stars,
            'text': _text.text.trim(),
            'version': version,
            'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
            'uid': Account.i.user?.uid,
            'createdAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 15));
      Track.event('feedback', {'stars': _stars});
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('feedback failed: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Couldn\'t send. Check your internet and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    const faces = [
      '',
      'Not useful',
      'Could be better',
      'Okay',
      'Good',
      'Love it',
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How is Sale Mela for you?',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 19,
                color: r.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Honest answers help most, good or bad.',
              style: TextStyle(color: r.muted),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    iconSize: 38,
                    onPressed: () => setState(() => _stars = i),
                    icon: Icon(
                      i <= _stars
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: i <= _stars ? const Color(0xFFF2A93B) : r.muted,
                    ),
                  ),
              ],
            ),
            Center(
              child: Text(
                faces[_stars],
                style: TextStyle(color: r.muted, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              maxLength: 500,
              maxLines: 4,
              minLines: 3,
              decoration: InputDecoration(
                hintText: 'What did you like? What was missing or confusing?',
                filled: true,
                fillColor: r.field,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: TextStyle(color: r.pink)),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: r.pink,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: _stars == 0 || _busy ? null : _send,
                child: Text(
                  _busy ? 'Sending…' : 'Send feedback',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
