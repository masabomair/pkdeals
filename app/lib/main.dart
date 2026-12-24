import 'analytics.dart';

import 'package:material_ui/material_ui.dart';

import 'account.dart';
import 'alerts.dart';
import 'push.dart';
import 'data.dart';
import 'inbox.dart';
import 'onboarding.dart';
import 'open.dart';
import 'screens.dart';
import 'taste.dart';
import 'ui.dart';
import 'updater.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Crashes.init(); // the app's own errors are reported to Firebase
  await Prefs.init();
  await Taste.init();
  Taste.onChanged = Account.i.pushPrefs; // taste follows the account
  themeChoice.value = Prefs.theme;
  try {
    await Alerts.init();
  } catch (_) {}
  Store.i.load();
  // optional login + analytics (does nothing until firebase_config.dart is filled in)
  Prefs.onChanged = () {
    Account.i.pushPrefs(); // sync saved items and alerts to the account
    Push.sync(); // follow/unfollow the brand's push topic
  };
  // Firebase first (login, analytics), then push alerts
  Account.i.init().then((_) => Push.init());
  // record a baseline so alerts only fire for changes after install
  // tapping a sale notification opens that brand's deals
  Alerts.onOpenBrand = openPayload;
  // check for sale changes every time the app opens (the background check
  // also runs every hour while the app is closed)
  Alerts.check().catchError((_) => <SaleAlert>[]);
  // and ask brands' sites about saved items (price drops, restocks)
  Alerts.checkSaved().catchError((_) => <SaleAlert>[]);
  Inbox.refreshUnread();
  runApp(const SaleMela());
}

/// The chosen theme ('system', 'light' or 'dark'), changed from Profile.
final themeChoice = ValueNotifier<String>('system');

ThemeMode _mode(String t) => t == 'light'
    ? ThemeMode.light
    : t == 'dark'
    ? ThemeMode.dark
    : ThemeMode.system;

class SaleMela extends StatelessWidget {
  const SaleMela({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: themeChoice,
    builder: (_, t, _) => MaterialApp(
      themeMode: _mode(t),
      title: 'Sale Mela',
      debugShowCheckedModeBanner: false,
      theme: rangTheme(Brightness.light),
      darkTheme: rangTheme(Brightness.dark),
      navigatorKey: navigatorKey,
      home: const _Start(),
    ),
  );
}

/// First run: setup, then the app. Afterwards straight to the app.
class _Start extends StatefulWidget {
  const _Start();
  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  bool _setup = !Prefs.onboarded;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 300),
    child: _setup
        ? Onboarding(onDone: () => setState(() => _setup = false))
        : const Shell(),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Updater.check(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = IndexedStack(
      index: _tab,
      children: [
        // rebuilt after setup is changed from Profile (new "shop for")
        ValueListenableBuilder<int>(
          valueListenable: setupRevision,
          builder: (_, v, _) => DealsScreen(
            key: ValueKey(v),
            onAlerts: () => setState(() => _tab = 1),
          ),
        ),
        const BrandsScreen(),
        SavedScreen(key: ValueKey(_tab == 2)),
        ProfileScreen(key: ValueKey(_tab == 3), theme: themeChoice),
      ],
    );
    if (isWide(context)) {
      // laptop / PC: navigation down the left side
      final r = RC.of(context);
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              labelType: NavigationRailLabelType.all,
              backgroundColor: r.bg,
              indicatorColor: r.soft,
              selectedIconTheme: IconThemeData(color: r.pink),
              selectedLabelTextStyle: TextStyle(
                color: r.pink,
                fontWeight: FontWeight.w700,
              ),
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/icon/rounded.png',
                    width: 44,
                    height: 44,
                  ),
                ),
              ),
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: Text('Home'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.storefront_outlined),
                  selectedIcon: Icon(Icons.storefront),
                  label: Text('Brands'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.favorite_border),
                  selectedIcon: Icon(Icons.favorite),
                  label: Text('Saved'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: Text('Profile'),
                ),
              ],
            ),
            VerticalDivider(width: 1, color: r.line),
            Expanded(child: pages),
          ],
        ),
      );
    }
    return Scaffold(
      body: pages,
      // a hairline on top instead of a solid block
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: RC.of(context).line)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront),
              label: 'Brands',
            ),
            NavigationDestination(
              icon: Icon(Icons.favorite_border),
              selectedIcon: Icon(Icons.favorite),
              label: 'Saved',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profile',
            ),
          ],
        ),
      ),
    );
  }
}
