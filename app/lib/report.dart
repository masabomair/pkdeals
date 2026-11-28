import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'account.dart';
import 'data.dart';
import 'ui.dart';

const contactEmail = 'salemela.app@gmail.com';

const _reasons = [
  ('price', 'Wrong price', Icons.sell_outlined),
  ('soldout', 'Sold out or not on sale', Icons.remove_shopping_cart_outlined),
  ('category', 'Wrong category, gender or details', Icons.category_outlined),
  ('broken', 'Link or photo doesn\'t work', Icons.link_off),
  ('other', 'Something else', Icons.more_horiz),
];

/// "Report a problem" on a product. Saved to Firestore `reports` (anyone can
/// add one, nobody can read them back; the owner reads them in the Firebase
/// console). Without Firebase it opens an email instead.
Future<void> reportProblem(BuildContext context, Deal d) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _ReportSheet(deal: d),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Thanks! We\'ll check this item.')),
    );
  }
}

class _ReportSheet extends StatefulWidget {
  final Deal deal;
  const _ReportSheet({required this.deal});
  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  String? _reason;
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final d = widget.deal;
    setState(() {
      _busy = true;
      _error = null;
    });
    final label = _reasons.firstWhere((x) => x.$1 == _reason).$2;
    if (!Account.i.ready) {
      // no Firebase (not set up): fall back to an email
      final body =
          'Problem: $label\nItem: ${d.title}\nBrand: ${Store.i.brandName(d.brand)}\n'
          'Price shown: ${rupees(d.price)}\nLink: ${d.url}\n\n${_note.text.trim()}';
      await launchUrl(
        Uri(
          scheme: 'mailto',
          path: contactEmail,
          query:
              'subject=${Uri.encodeComponent('Problem with an item')}&body=${Uri.encodeComponent(body)}',
        ),
      );
      if (mounted) Navigator.pop(context, false);
      return;
    }
    try {
      await FirebaseFirestore.instance
          .collection('reports')
          .add({
            'deal': d.id,
            'brand': d.brand,
            'title': d.title,
            'url': d.url,
            'price': d.price,
            'reason': _reason,
            'note': _note.text.trim(),
            'uid': Account.i.user?.uid,
            'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
            'createdAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 15));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('report failed: $e');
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
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Report a problem',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 19,
                color: r.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.deal.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: r.muted),
            ),
            const SizedBox(height: 14),
            for (final (id, label, icon) in _reasons)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _reason = id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _reason == id ? r.soft : null,
                      border: Border.all(
                        color: _reason == id ? r.pink : r.line,
                        width: 1.4,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          size: 20,
                          color: _reason == id ? r.pink : r.ink,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: r.ink,
                            ),
                          ),
                        ),
                        if (_reason == id)
                          Icon(Icons.check_circle, size: 20, color: r.pink),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            TextField(
              controller: _note,
              maxLength: 300,
              maxLines: 3,
              minLines: 2,
              decoration: InputDecoration(
                hintText: 'Anything to add? (optional)',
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
                onPressed: _reason == null || _busy ? null : _send,
                child: Text(
                  _busy ? 'Sending…' : 'Send report',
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
