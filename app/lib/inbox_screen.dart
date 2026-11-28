import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'inbox.dart';
import 'open.dart';
import 'ui.dart';

/// The bell: past sale alerts and saved-item alerts, newest first.
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<InboxItem>? _items;
  int _seen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seen = await Inbox.lastSeen();
    final items = await Inbox.items();
    await Inbox.markAllRead();
    if (mounted) {
      setState(() {
        _seen = seen;
        _items = items;
      });
    }
  }

  String _when(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Just now';
    if (d.inDays < 7) return ago(t);
    return '${t.day}/${t.month}/${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: r.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Notifications',
          style: TextStyle(fontWeight: FontWeight.w800, color: r.ink),
        ),
        actions: [
          if (items != null && items.isNotEmpty)
            TextButton(
              onPressed: () async {
                await Inbox.clear();
                setState(() => _items = []);
              },
              child: Text('Clear', style: TextStyle(color: r.pink)),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Centered(
        child: items == null
            ? const SizedBox()
            : items.isEmpty
            ? _empty(r)
            : RefreshIndicator(
                color: r.pink,
                onRefresh: _load,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, indent: 72, color: r.line),
                  itemBuilder: (c, i) => _row(c, r, items[i]),
                ),
              ),
      ),
    );
  }

  Widget _row(BuildContext c, RC r, InboxItem it) {
    final isItem = it.open.startsWith('deal:');
    final brandId = isItem ? it.open.substring(5).split('-').first : it.open;
    final b = Store.i.brandById[brandId];
    final fresh = it.time > _seen;
    return InkWell(
      onTap: it.open.isEmpty ? null : () => openPayload(it.open),
      child: Container(
        color: fresh ? r.soft.withValues(alpha: .45) : null,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                b != null
                    ? Monogram(b.id, b.name, size: 44)
                    : CircleAvatar(
                        radius: 22,
                        backgroundColor: r.soft,
                        child: Icon(Icons.sell_outlined, color: r.pink),
                      ),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: r.pink,
                      shape: BoxShape.circle,
                      border: Border.all(color: r.bg, width: 2),
                    ),
                    child: Icon(
                      isItem ? Icons.favorite : Icons.local_offer,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    it.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: fresh ? FontWeight.w800 : FontWeight.w700,
                      color: r.ink,
                      fontSize: 14.5,
                    ),
                  ),
                  if (it.body.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      it.body,
                      style: TextStyle(
                        color: r.muted,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 5),
                  Text(
                    _when(it.at),
                    style: TextStyle(
                      color: r.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            if (fresh)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 6),
                child: CircleAvatar(radius: 4, backgroundColor: r.pink),
              ),
          ],
        ),
      ),
    );
  }

  Widget _empty(RC r) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: r.soft,
            child: Icon(
              Icons.notifications_none_rounded,
              size: 36,
              color: r.pink,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No notifications yet',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 17,
              color: r.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Turn on Alert for brands in the Brands tab, or save items with the heart. '
            "When a sale starts or a saved item's price drops, it shows up here.",
            textAlign: TextAlign.center,
            style: TextStyle(color: r.muted, height: 1.4),
          ),
        ],
      ),
    ),
  );
}

/// The bell in the top bar, with a dot for unread notifications.
class InboxBell extends StatelessWidget {
  const InboxBell({super.key});
  @override
  Widget build(BuildContext context) {
    final r = RC.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: Inbox.unread,
      builder: (c, n, _) => IconButton(
        tooltip: 'Notifications',
        onPressed: () =>
            Navigator.of(c)
                .push(MaterialPageRoute(builder: (_) => const InboxScreen())),
        icon: Badge(
          isLabelVisible: n > 0,
          backgroundColor: r.pink,
          label: Text(n > 9 ? '9+' : '$n'),
          child: Icon(Icons.notifications_none_rounded, color: r.ink),
        ),
      ),
    );
  }
}
