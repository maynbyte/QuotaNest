import 'dart:async';
import 'package:flutter/material.dart';
import 'art.dart';
import 'model.dart';

part 'detail.dart';
part 'forms.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Bootstrap());
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  late Future<QuotaStore> task = QuotaStore.open();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<QuotaStore>(
      future: task,
      builder: (context, snapshot) {
        if (snapshot.hasData) return QuotaNestApp(snapshot.requireData);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: Palette.light.bg,
            body: Center(
              child: snapshot.hasError
                  ? FilledButton(
                      onPressed: () => setState(() => task = QuotaStore.open()),
                      child: const Text('Could not open QuotaNest. Retry'),
                    )
                  : const CircularProgressIndicator(color: Color(0xFF5845DD)),
            ),
          ),
        );
      },
    );
  }
}

class Palette {
  final bool dark;
  final Color bg, card, border, ink, muted;
  final Color accent, tint, onAccent;
  final Color danger, warn, ok;

  const Palette._({
    required this.dark,
    required this.bg,
    required this.card,
    required this.border,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.tint,
    required this.onAccent,
    required this.danger,
    required this.warn,
    required this.ok,
  });

  static const light = Palette._(
    dark: false,
    bg: Color(0xFFF5F6FB),
    card: Colors.white,
    border: Color(0xFFE7E8F2),
    ink: Color(0xFF1C1C36),
    muted: Color(0xFF63677F),
    accent: Color(0xFF5845DD),
    tint: Color(0xFFEDEBFF),
    onAccent: Colors.white,
    danger: Color(0xFFB22C43),
    warn: Color(0xFFA75010),
    ok: Color(0xFF057058),
  );

  static const night = Palette._(
    dark: true,
    bg: Color(0xFF131420),
    card: Color(0xFF1D1E30),
    border: Color(0xFF2D2F47),
    ink: Color(0xFFF3F4FA),
    muted: Color(0xFFA4A8C2),
    accent: Color(0xFF9C8FFF),
    tint: Color(0xFF2A264A),
    onAccent: Color(0xFF131420),
    danger: Color(0xFFFF7A8F),
    warn: Color(0xFFF4A950),
    ok: Color(0xFF4CD6AC),
  );

  static Palette of(BuildContext c) =>
      Theme.of(c).brightness == Brightness.dark ? night : light;
}

class QuotaNestApp extends StatelessWidget {
  final QuotaStore store;
  const QuotaNestApp(this.store, {super.key});

  ThemeData _theme(Palette p) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF5845DD),
      brightness: p.dark ? Brightness.dark : Brightness.light,
      primary: p.accent,
      onPrimary: p.onAccent,
      surface: p.card,
      onSurface: p.ink,
      error: p.danger,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: p.dark ? Brightness.dark : Brightness.light,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        foregroundColor: p.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: p.card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: p.border),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: p.accent, width: 1.6),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        title: 'QuotaNest',
        debugShowCheckedModeBanner: false,
        theme: _theme(Palette.light),
        darkTheme: _theme(Palette.night),
        themeMode: store.dark ? ThemeMode.dark : ThemeMode.light,
        home: QuotaHome(store: store),
      ),
    );
  }
}

void showToast(BuildContext context, String message) {
  if (!context.mounted || message.isEmpty) return;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(milliseconds: 3200),
      ),
    );
}

class QuotaHome extends StatefulWidget {
  final QuotaStore store;
  const QuotaHome({super.key, required this.store});

  @override
  State<QuotaHome> createState() => _QuotaHomeState();
}

class _QuotaHomeState extends State<QuotaHome> with WidgetsBindingObserver {
  int _tab = 0;
  Timer? _tickTimer;
  Timer? _syncTimer;
  int _nowMs = DateTime.now().millisecondsSinceEpoch;

  QuotaStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    nativeChannel.setMethodCallHandler((call) async {
      if (call.method == 'sharedText' && call.arguments is String) {
        _openSmartImport(initialText: call.arguments as String, fromShare: true);
      }
      return null;
    });
    _checkPendingShare();
    store.syncAll();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      final hadDue = store.rows.any((r) => r.next > 0 && r.next <= now && !r.live);
      if (hadDue) store.rollover(now);
      setState(() => _nowMs = now);
    });
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) store.syncAll();
    });
  }

  Future<void> _checkPendingShare() async {
    final shared = await store.takePendingShare();
    if (shared != null && shared.isNotEmpty && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSmartImport(initialText: shared, fromShare: true);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      store.rollover();
      store.syncAll();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tickTimer?.cancel();
    _syncTimer?.cancel();
    super.dispose();
  }

  void _openSmartImport({
    String initialText = '',
    String targetId = '',
    String fallbackProvider = '',
    bool fromShare = false,
  }) {
    if (store.demo) store.endDemo();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SmartImportPage(
          store: store,
          initialText: initialText,
          targetId: targetId,
          fallbackProvider: fallbackProvider,
          fromShare: fromShare,
        ),
      ),
    );
  }

  void _openPicker({bool api = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PickerPage(store: store, initialApi: api),
      ),
    );
  }

  void _openManual(String provider) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ManualTrackerPage(store: store, provider: provider),
      ),
    );
  }

  void _openApi(String provider) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ApiTrackerPage(store: store, provider: provider),
      ),
    );
  }

  void _openDetail(String id) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailPage(store: store, trackerId: id),
      ),
    );
  }

  void _openAbout() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AboutPage()),
    );
  }

  Future<void> _refreshAll() async {
    final msg = await store.syncAll(force: true);
    if (mounted && msg != null) showToast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final hasLive = store.rows.any((r) => r.live);
        return PopScope(
          canPop: _tab == 0 && !store.demo,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (_tab != 0) {
              setState(() => _tab = 0);
            } else if (store.demo) {
              store.endDemo();
            }
          },
          child: Scaffold(
            appBar: AppBar(
              titleSpacing: 16,
              title: Row(
                children: [
                  const BrandMark(size: 30),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      'QuotaNest',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                if (!store.demo)
                  IconButton(
                    tooltip: 'Smart import from text or clipboard',
                    icon: const Icon(Icons.content_paste_go_rounded),
                    onPressed: () => _openSmartImport(),
                  ),
                if (hasLive)
                  IconButton(
                    tooltip: 'Refresh connected accounts',
                    icon: store.busy.isNotEmpty
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: p.accent,
                            ),
                          )
                        : const Icon(Icons.refresh_rounded),
                    onPressed: store.busy.isNotEmpty ? null : _refreshAll,
                  ),
                PopupMenuButton<String>(
                  tooltip: 'More options',
                  onSelected: (value) {
                    if (value == 'dark') store.toggleDark();
                    if (value == 'about') _openAbout();
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'dark',
                      child: Row(
                        children: [
                          Icon(
                            store.dark
                                ? Icons.light_mode_outlined
                                : Icons.dark_mode_outlined,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Text(store.dark ? 'Light mode' : 'Dark mode'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'about',
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 20),
                          SizedBox(width: 10),
                          Text('About and privacy'),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 4),
              ],
            ),
            body: CenteredBody(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (store.demo) _demoBanner(p),
                  if (_tab == 0) _overview(p),
                  if (_tab == 1) _schedule(p),
                  if (_tab == 2) _activity(p),
                ],
              ),
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              backgroundColor: p.card,
              indicatorColor: p.tint,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.grid_view_outlined),
                  selectedIcon: Icon(Icons.grid_view_rounded),
                  label: 'Overview',
                ),
                NavigationDestination(
                  icon: Icon(Icons.schedule_outlined),
                  selectedIcon: Icon(Icons.schedule_rounded),
                  label: 'Resets',
                ),
                NavigationDestination(
                  icon: Icon(Icons.show_chart_rounded),
                  selectedIcon: Icon(Icons.show_chart_rounded),
                  label: 'Activity',
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _demoBanner(Palette p) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              'Sample data',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w700, color: p.ink, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: store.endDemo,
            child: const Text('Exit demo'),
          ),
        ],
      ),
    );
  }

  Widget _overview(Palette p) {
    if (store.rows.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroBanner(
            eyebrow: 'USAGE TRACKER',
            headline: 'Know your\nAI limits.',
            subtitle: 'See what’s left and when your limits reset.',
            ctaLabel: 'Add provider',
            onCta: () => _openPicker(),
          ),
          SectionTitle(
            title: 'Connect an API',
            actionLabel: 'Try demo',
            onAction: store.startDemo,
          ),
          ProviderListBox(
            providerIds: linkedProviders,
            onTap: _openApi,
          ),
          SectionTitle(
            title: 'Track a subscription',
            actionLabel: 'Smart import',
            actionIcon: Icons.content_paste_go_rounded,
            onAction: () => _openSmartImport(),
          ),
          ProviderListBox(
            providerIds: personalProviders,
            onTap: _openManual,
          ),
        ],
      );
    }

    final up = store.upcoming(_nowMs);
    final nextTracker = up.isNotEmpty ? up.first : null;
    final warnCount = store.rows
        .where((a) => !a.isStale(_nowMs) && (a.ratio ?? 0) >= 80)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (nextTracker != null)
          HeroBanner(
            eyebrow: isApiTokens(nextTracker.p) && !nextTracker.capped
                ? 'NEXT PERIOD'
                : 'NEXT RESET',
            eyebrowIcon: Icons.schedule_rounded,
            headline: countdown(nextTracker.next, _nowMs),
            secondaryTitle: nextTracker.fullName,
            subtitle: formatStamp(nextTracker.next),
            onTap: () => _openDetail(nextTracker.id),
          )
        else
          HeroBanner(
            eyebrow: 'OVERVIEW',
            headline: '${store.rows.length} tracker${store.rows.length == 1 ? '' : 's'}',
            subtitle: warnCount > 0 ? '$warnCount at 80% or above' : 'No upcoming resets',
          ),
        SectionTitle(
          title: 'Your providers',
          actionLabel: store.demo ? 'Use my data' : 'Add provider',
          actionIcon: Icons.add_rounded,
          onAction: store.demo ? store.endDemo : () => _openPicker(),
        ),
        for (final r in store.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TrackerCard(
              tracker: r,
              nowMs: _nowMs,
              busy: store.busy.contains(r.id),
              onTap: () => _openDetail(r.id),
            ),
          ),
      ],
    );
  }

  Widget _schedule(Palette p) {
    final items = store.upcoming(_nowMs);
    final due = store.dueLive(_nowMs);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHeading(
          title: 'Reset schedule',
          subtitle: 'Times are shown in your device’s time zone.',
        ),
        if (due.isNotEmpty) ...[
          const InfoNote(
            'Previous reporting window ended. Refresh to load the new usage.',
          ),
          for (final r in due)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TrackerCard(
                tracker: r,
                nowMs: _nowMs,
                busy: store.busy.contains(r.id),
                onTap: () => _openDetail(r.id),
              ),
            ),
        ],
        if (items.isNotEmpty)
          for (final r in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SurfaceCard(
                onTap: () => _openDetail(r.id),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            formatStamp(r.next),
                            style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TagPill(countdown(r.next, _nowMs)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        ProviderLogo(r.p),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.fullName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15.5,
                                  color: p.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${cycles[r.cycle] ?? r.cycle} · ${r.live ? (r.isFeed ? 'Auto sync' : isApiTokens(r.p) ? (r.capped ? 'Personal budget' : 'Reporting period') : 'Key limit') : 'Manual schedule'}',
                                style: TextStyle(color: p.muted, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: p.muted),
                      ],
                    ),
                  ],
                ),
              ),
            )
        else
          const EmptyBox(
            icon: Icons.schedule_rounded,
            title: 'No upcoming resets',
            subtitle: 'Choose a reset date when you add or edit a tracker.',
          ),
        if (!store.demo) ...[
          const SizedBox(height: 6),
          SecondaryButton(
            label: 'Add provider',
            icon: Icons.add_rounded,
            onPressed: () => _openPicker(),
          ),
        ],
      ],
    );
  }

  Widget _activity(Palette p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHeading(
          title: 'Activity',
          subtitle: 'Recent changes on this device.',
        ),
        HistoryList(events: store.history),
      ],
    );
  }
}

class CenteredBody extends StatelessWidget {
  final Widget child;
  const CenteredBody({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 84),
          child: child,
        ),
      ),
    );
  }
}

class HeroBanner extends StatelessWidget {
  final String eyebrow;
  final IconData? eyebrowIcon;
  final String headline;
  final String? secondaryTitle;
  final String subtitle;
  final String? ctaLabel;
  final VoidCallback? onCta;
  final VoidCallback? onTap;

  const HeroBanner({
    super.key,
    required this.eyebrow,
    this.eyebrowIcon,
    required this.headline,
    this.secondaryTitle,
    required this.subtitle,
    this.ctaLabel,
    this.onCta,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.9, -0.7),
            end: Alignment(1, 0.8),
            colors: [Color(0xFF29235E), Color(0xFF4532B5), Color(0xFF6552EB)],
            stops: [0.0, 0.58, 1.0],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: OrbitBackdrop()),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: FractionallySizedBox(
                widthFactor: 0.74,
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (eyebrowIcon != null) ...[
                          Icon(eyebrowIcon, size: 15, color: const Color(0xFFD6D0FF)),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            eyebrow,
                            style: const TextStyle(
                              fontSize: 10.5,
                              letterSpacing: 1.4,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFD6D0FF),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      headline,
                      style: const TextStyle(
                        fontSize: 28,
                        height: 1.15,
                        letterSpacing: -0.9,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (secondaryTitle != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        secondaryTitle!,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFFE0DEFB),
                        height: 1.4,
                      ),
                    ),
                    if (ctaLabel != null && onCta != null) ...[
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: onCta,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFAFF6D6),
                          foregroundColor: const Color(0xFF1B2646),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(
                          ctaLabel!,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(25),
        onTap: onTap,
        child: content,
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  const SectionTitle({
    super.key,
    required this.title,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: p.ink,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton.icon(
              onPressed: onAction,
              icon: actionIcon != null
                  ? Icon(actionIcon, size: 17)
                  : const SizedBox.shrink(),
              label: Text(actionLabel!),
              style: TextButton.styleFrom(
                foregroundColor: p.accent,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
        ],
      ),
    );
  }
}

class PageHeading extends StatelessWidget {
  final String title;
  final String? subtitle;
  const PageHeading({super.key, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
              color: p.ink,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(subtitle!, style: TextStyle(color: p.muted, fontSize: 14)),
          ],
        ],
      ),
    );
  }
}

class SurfaceCard extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const SurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(17),
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: p.border),
    );
    return Material(
      color: p.card,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            )
          : Padding(padding: padding, child: child),
    );
  }
}

class UsageMeter extends StatelessWidget {
  final Tracker tracker;
  const UsageMeter(this.tracker, {super.key});

  @override
  Widget build(BuildContext context) {
    final r = tracker.ratio;
    if (r == null) return const SizedBox.shrink();
    final p = Palette.of(context);
    final spec = providers[tracker.p] ?? providers['custom']!;
    final barColor = r >= 100
        ? const Color(0xFFD44C61)
        : r >= 80
            ? const Color(0xFFE48B37)
            : Color(spec.colorValue);
    final clamped = (r / 100).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: LinearProgressIndicator(
          value: clamped,
          minHeight: 8,
          backgroundColor: p.border,
          valueColor: AlwaysStoppedAnimation<Color>(barColor),
        ),
      ),
    );
  }
}

class TrackerCard extends StatelessWidget {
  final Tracker tracker;
  final int nowMs;
  final bool busy;
  final VoidCallback onTap;

  const TrackerCard({
    super.key,
    required this.tracker,
    required this.nowMs,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final r = tracker.ratio;
    final isOld = tracker.isStale(nowMs);
    final pctColor = r != null && r >= 100
        ? p.danger
        : r != null && r >= 80
            ? p.warn
            : p.ink;
    final leftCaption = isOld
        ? 'Previous window'
        : tracker.unit == 'percent'
            ? '${formatNum(roundFixed(100 - tracker.used, 5))}% left'
            : tracker.summary;

    return SurfaceCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProviderLogo(tracker.p),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tracker.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        if (tracker.live) ...[
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: BoxDecoration(
                              color: p.ok,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                        Flexible(
                          child: Text(
                            '${tracker.caption} · ${tracker.live ? (tracker.isFeed ? 'Auto' : 'API') : 'Manual'}',
                            style: TextStyle(fontSize: 12, color: p.muted),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isOld)
                Text('—', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.ink))
              else if (tracker.capped)
                Text(
                  tracker.pct,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                    color: pctColor,
                  ),
                )
              else
                Icon(Icons.chevron_right_rounded, color: p.muted),
            ],
          ),
          if (!isOld) UsageMeter(tracker),
          if (!tracker.capped || isOld) const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 4,
            spacing: 8,
            children: [
              Text(leftCaption, style: TextStyle(fontSize: 12, color: p.muted)),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isOld && tracker.next > 0) ...[
                    Icon(Icons.schedule_rounded, size: 13.5, color: p.muted),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    isOld
                        ? 'Refresh needed'
                        : tracker.next > 0
                            ? countdown(tracker.next, nowMs)
                            : 'No reset',
                    style: TextStyle(
                      fontSize: 12,
                      color: p.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (tracker.error.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Sync failed · Tap for details',
              style: TextStyle(fontSize: 12, color: p.danger, fontWeight: FontWeight.w600),
            ),
          ] else if (busy) ...[
            const SizedBox(height: 8),
            Text('Refreshing…', style: TextStyle(fontSize: 12, color: p.muted)),
          ],
        ],
      ),
    );
  }
}

class ProviderListBox extends StatelessWidget {
  final List<String> providerIds;
  final ValueChanged<String> onTap;

  const ProviderListBox({
    super.key,
    required this.providerIds,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 15),
      child: Column(
        children: [
          for (var i = 0; i < providerIds.length; i++) ...[
            if (i > 0) Divider(height: 1, color: p.border),
            InkWell(
              onTap: () => onTap(providerIds[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Row(
                  children: [
                    ProviderLogo(providerIds[i], size: 39),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            providers[providerIds[i]]!.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15.5,
                              color: p.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            providers[providerIds[i]]!.subtitle,
                            style: TextStyle(fontSize: 13, color: p.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded, size: 20, color: p.muted),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class HistoryList extends StatelessWidget {
  final List<HistoryEvent> events;
  const HistoryList({super.key, required this.events});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    if (events.isEmpty) {
      return const EmptyBox(
        icon: Icons.show_chart_rounded,
        title: 'No activity yet',
        subtitle: 'Manual updates, smart imports, resets and synced usage will appear here.',
      );
    }
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 15),
      child: Column(
        children: [
          for (var i = 0; i < events.length; i++) ...[
            if (i > 0) Divider(height: 1, color: p.border),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProviderLogo(events[i].p, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          events[i].name,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${events[i].action} · ${events[i].value}',
                          style: TextStyle(fontSize: 13.5, color: p.muted),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatStamp(events[i].at),
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class InfoNote extends StatelessWidget {
  final String text;
  final IconData icon;
  const InfoNote(this.text, {super.key, this.icon = Icons.info_outline_rounded});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1, right: 9),
            child: Icon(icon, size: 18, color: p.accent),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, height: 1.45, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class DataRowItem extends StatelessWidget {
  final String label;
  final String value;
  const DataRowItem(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(label, style: TextStyle(fontSize: 14, color: p.muted)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: p.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TagPill extends StatelessWidget {
  final String text;
  const TagPill(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: p.accent,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class EmptyBox extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const EmptyBox({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
      child: Column(
        children: [
          Icon(icon, size: 32, color: p.accent),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.ink),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: p.muted),
          ),
        ],
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  const PrimaryButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: double.infinity,
      height: 51,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        icon: icon != null ? Icon(icon, size: 19) : const SizedBox.shrink(),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  const SecondaryButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: double.infinity,
      height: 51,
      child: FilledButton.tonalIcon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: p.tint,
          foregroundColor: p.accent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        icon: icon != null ? Icon(icon, size: 19) : const SizedBox.shrink(),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class DangerButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const DangerButton({super.key, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: double.infinity,
      height: 51,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: p.danger,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class SegmentToggle extends StatelessWidget {
  final String leftLabel;
  final String rightLabel;
  final bool rightSelected;
  final ValueChanged<bool> onChanged;

  const SegmentToggle({
    super.key,
    required this.leftLabel,
    required this.rightLabel,
    required this.rightSelected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget tab(String text, bool active, VoidCallback onTap) {
      return Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? p.card : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: active ? p.accent : p.muted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 16),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.border,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          tab(leftLabel, !rightSelected, () => onChanged(false)),
          tab(rightLabel, rightSelected, () => onChanged(true)),
        ],
      ),
    );
  }
}

class DashboardLinkButton extends StatelessWidget {
  final String provider;
  final QuotaStore store;
  const DashboardLinkButton({super.key, required this.provider, required this.store});

  @override
  Widget build(BuildContext context) {
    if (provider == 'custom' || provider == 'antigravity') {
      return const SizedBox.shrink();
    }
    final label = provider == 'gemini'
        ? 'Open Gemini'
        : linkedProviders.contains(provider)
            ? 'Open provider site'
            : 'Open provider dashboard';
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => store.openDashboard(provider),
        icon: const Icon(Icons.open_in_new_rounded, size: 17),
        label: Text(label),
        style: TextButton.styleFrom(padding: EdgeInsets.zero),
      ),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const sections = [
      (
        'Subscriptions',
        'Track consumer plans three ways: enter values manually, share or paste usage text from your provider for instant Smart Import, or connect an optional HTTPS JSON auto-sync endpoint to refresh automatically every 5 minutes while open.',
      ),
      (
        'API connections',
        'Usage is checked on connection, when you refresh, and about every 5 minutes while open. Reports may lag. QuotaNest does not send prompts. An API account is separate from a chat plan.',
      ),
      (
        'Limits and resets',
        'API token budgets restart at the start of each UTC month. OpenRouter uses the key’s own cycle. Manual and smart-imported schedules follow the device clock. Auto-sync endpoints report their own reset timestamp.',
      ),
      (
        'Data on this phone',
        'Account labels, reports and up to 240 changes are kept in private app storage. Saved API keys and auto-sync Bearer tokens are encrypted using Android Keystore. Remove a tracker to erase its saved credential and local history.',
      ),
      (
        'Version 1.1',
        'Independent tracker built with Flutter. No affiliation with the listed providers.',
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('About QuotaNest')),
      body: CenteredBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageHeading(title: 'Usage and privacy'),
            for (final s in sections)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.$1,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.$2,
                        style: TextStyle(fontSize: 14, height: 1.5, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
