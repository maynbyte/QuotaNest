part of 'main.dart';

class DetailPage extends StatefulWidget {
  final QuotaStore store;
  final String trackerId;

  const DetailPage({
    super.key,
    required this.store,
    required this.trackerId,
  });

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  Timer? _timer;
  int _nowMs = DateTime.now().millisecondsSinceEpoch;

  QuotaStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      store.rollover(now);
      setState(() => _nowMs = now);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh(Tracker r) async {
    final err = await store.syncTracker(r);
    if (!mounted) return;
    showToast(context, err ?? 'Usage refreshed');
  }

  void _openEdit(Tracker r) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => linkedProviders.contains(r.p)
            ? ApiTrackerPage(store: store, provider: r.p, existing: r)
            : ManualTrackerPage(
                store: store,
                provider: r.p,
                existing: r,
                initialFeedMode: r.isFeed,
              ),
      ),
    );
  }

  void _openLog(Tracker r) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LogUsagePage(store: store, trackerId: r.id),
      ),
    );
  }

  void _openSmartImport(Tracker r) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SmartImportPage(
          store: store,
          targetId: r.id,
          fallbackProvider: r.p,
        ),
      ),
    );
  }

  void _openRates(Tracker r) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RateLimitsPage(store: store, tracker: r),
      ),
    );
  }

  Future<void> _confirmRemove(Tracker r) async {
    final msg = r.live && !r.isFeed
        ? 'This erases the saved key and local tracker history. Revoke the key separately at the provider.'
        : r.isFeed && r.hasToken
            ? 'This erases the tracker, its saved Bearer token, and local history.'
            : 'This erases the tracker and its local history.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${r.title}?'),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep tracker'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: Palette.of(ctx).danger),
            child: const Text('Remove from phone'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await store.removeTracker(r);
      if (mounted) {
        Navigator.of(context).pop();
        showToast(context, 'Tracker removed');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final r = store.byId(widget.trackerId);
        if (r == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Tracker details')),
            body: const CenteredBody(
              child: EmptyBox(
                icon: Icons.info_outline_rounded,
                title: 'Tracker not found',
                subtitle: 'This tracker may have been removed.',
              ),
            ),
          );
        }

        final isOld = r.isStale(_nowMs);
        final ratioVal = r.ratio;
        final rest = r.capped ? roundFixed(r.limit! - r.used, 6) : null;
        final isBusy = store.busy.contains(r.id);
        final recent = store.history.where((e) => e.id == r.id).take(5).toList();

        return Scaffold(
          appBar: AppBar(title: const Text('Tracker details')),
          body: CenteredBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ProviderLogo(r.p),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.title,
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                    color: p.ink,
                                  ),
                                ),
                                Text(
                                  r.caption,
                                  style: TextStyle(fontSize: 13.5, color: p.muted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit tracker',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _openEdit(r),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        formatValue(r.used, r.unit),
                        style: TextStyle(
                          fontSize: 31,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.9,
                          color: p.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${isOld ? 'Previous window · ' : ''}${r.balance ? 'Available balance' : r.unit == 'percent' ? 'Used' : (r.unit == 'USD' || r.unit == 'CNY' ? 'Spent' : '${units[r.unit] ?? r.unit} used')}',
                        style: TextStyle(fontSize: 14, color: p.muted),
                      ),
                      UsageMeter(r),
                      const SizedBox(height: 6),
                      if (r.capped) ...[
                        DataRowItem(
                          isApiTokens(r.p) ? 'Personal budget' : 'Limit',
                          formatValue(r.limit!, r.unit),
                        ),
                        DataRowItem(
                          rest! < 0 ? 'Over limit' : 'Remaining',
                          formatValue(rest.abs(), r.unit),
                        ),
                      ] else if (!r.balance)
                        const DataRowItem('Limit', 'Not set'),
                      if (r.next > 0) ...[
                        DataRowItem(
                          isOld ? 'Window ended' : 'Next reset',
                          formatStamp(r.next),
                        ),
                        DataRowItem(
                          '${cycles[r.cycle] ?? r.cycle}${r.live && !r.isFeed ? ' · UTC' : ''}',
                          countdown(r.next, _nowMs),
                        ),
                      ] else
                        const DataRowItem('Reset', 'None'),
                      if (r.isFeed) DataRowItem('Auto-sync host', r.feedHost),
                      if (r.live && r.extra.isNotEmpty)
                        for (final pair in r.extra) DataRowItem(pair[0], pair[1]),
                      DataRowItem(
                        r.live
                            ? 'Last synced'
                            : r.reset
                                ? 'Estimated reset'
                                : 'Last entry',
                        formatStamp(r.updated),
                      ),
                    ],
                  ),
                ),
                if (r.error.isNotEmpty)
                  InfoNote(r.error)
                else if (isOld)
                  const InfoNote('This window has ended. Refresh to check the new usage.')
                else if (ratioVal != null && ratioVal >= 100)
                  const InfoNote('You reached the tracked limit.')
                else if (ratioVal != null && ratioVal >= 80)
                  InfoNote('You have used ${r.pct} of this limit.'),
                const SizedBox(height: 8),
                if (r.live) ...[
                  PrimaryButton(
                    label: isBusy ? 'Refreshing…' : 'Refresh now',
                    icon: Icons.refresh_rounded,
                    onPressed: isBusy ? null : () => _refresh(r),
                  ),
                  InfoNote(
                    r.isFeed
                        ? 'Auto-synced subscription. Checks your HTTPS JSON endpoint every 5 minutes while open and on resume.'
                        : providers[r.p]!.guide,
                  ),
                ] else ...[
                  PrimaryButton(
                    label: 'Update usage',
                    icon: Icons.add_rounded,
                    onPressed: () => _openLog(r),
                  ),
                  if (!store.demo) ...[
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: 'Smart paste / import',
                      icon: Icons.content_paste_go_rounded,
                      onPressed: () => _openSmartImport(r),
                    ),
                  ],
                  InfoNote(
                    r.reset
                        ? 'The schedule reset this local counter. Check your provider, share/paste usage text, or enable Auto-sync URL in Edit.'
                        : 'Tap Smart paste or Share text from your provider to auto-fill usage and reset time, or configure an Auto-sync URL in Edit.',
                  ),
                ],
                if (isApiTokens(r.p)) ...[
                  const SizedBox(height: 4),
                  SecondaryButton(
                    label: 'View model rate limits',
                    icon: Icons.speed_rounded,
                    onPressed: () => _openRates(r),
                  ),
                ],
                const SizedBox(height: 4),
                DashboardLinkButton(provider: r.p, store: store),
                const SizedBox(height: 16),
                Text(
                  'Recent changes',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 10),
                HistoryList(events: recent),
                const SizedBox(height: 12),
                DangerButton(
                  label: r.live && !r.isFeed ? 'Disconnect account' : 'Remove tracker',
                  onPressed: () => _confirmRemove(r),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class LogUsagePage extends StatefulWidget {
  final QuotaStore store;
  final String trackerId;

  const LogUsagePage({
    super.key,
    required this.store,
    required this.trackerId,
  });

  @override
  State<LogUsagePage> createState() => _LogUsagePageState();
}

class _LogUsagePageState extends State<LogUsagePage> {
  String _mode = 'used';
  final _amountCtrl = TextEditingController();

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(Tracker r) async {
    try {
      final saved = await widget.store.logUsage(
        tracker: r,
        mode: _mode,
        valueText: _amountCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      showToast(
        context,
        saved ? 'Usage saved' : 'Window reset. Check the current amount.',
      );
    } on FormatException catch (e) {
      showToast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final r = widget.store.byId(widget.trackerId);
    if (r == null) {
      return Scaffold(appBar: AppBar(title: const Text('Update usage')));
    }
    final modes = <String, String>{
      'used': 'Set total used',
      if (r.capped) 'left': 'Set remaining',
      'add': 'Add to current usage',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Update usage')),
      body: CenteredBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ProviderLogo(r.p),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.title,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: p.ink,
                              ),
                            ),
                            Text(r.caption, style: TextStyle(color: p.muted, fontSize: 13.5)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DataRowItem('Current', r.summary),
                  DashboardLinkButton(provider: r.p, store: widget.store),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FormFieldLabel('Update method'),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: modes.containsKey(_mode) ? _mode : 'used',
              items: [
                for (final e in modes.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _mode = v ?? 'used'),
            ),
            const SizedBox(height: 14),
            FormFieldLabel(units[r.unit] ?? r.unit),
            TextField(
              key: const Key('log-amount-field'),
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              maxLength: 80,
              decoration: InputDecoration(
                counterText: '',
                hintText: r.unit == 'percent' ? 'e.g. 45' : '0',
              ),
            ),
            if (r.unit == 'percent')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'You can paste “45% used” or “55% left”.',
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
              ),
            const SizedBox(height: 18),
            PrimaryButton(
              label: 'Save usage',
              icon: Icons.check_rounded,
              onPressed: () => _save(r),
            ),
            if (!widget.store.demo) ...[
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Smart paste / import',
                icon: Icons.content_paste_go_rounded,
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                    builder: (_) => SmartImportPage(
                      store: widget.store,
                      targetId: r.id,
                      fallbackProvider: r.p,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'Edit limit, reset, or auto-sync',
              icon: Icons.edit_outlined,
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (_) => ManualTrackerPage(
                    store: widget.store,
                    provider: r.p,
                    existing: r,
                    initialFeedMode: r.isFeed,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RateLimitsPage extends StatefulWidget {
  final QuotaStore store;
  final Tracker tracker;

  const RateLimitsPage({
    super.key,
    required this.store,
    required this.tracker,
  });

  @override
  State<RateLimitsPage> createState() => _RateLimitsPageState();
}

class _RateLimitsPageState extends State<RateLimitsPage> {
  String _projectId = '';
  String _projectName = '';
  bool _loading = true;
  RateResponse? _response;

  @override
  void initState() {
    super.initState();
    _load('', '');
  }

  Future<void> _load(String projectId, String projectName) async {
    setState(() {
      _projectId = projectId;
      _projectName = projectName;
      _loading = true;
      _response = null;
    });
    final res = await widget.store.loadRates(widget.tracker, projectId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _response = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final selecting = widget.tracker.p == 'openai' && _projectId.isEmpty;
    final res = _response;

    return Scaffold(
      appBar: AppBar(title: const Text('Model rate limits')),
      body: CenteredBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeading(
              title: selecting
                  ? 'Select project'
                  : (_projectName.isNotEmpty ? _projectName : 'Organization limits'),
              subtitle: selecting
                  ? 'Choose a project to see its current API limits.'
                  : 'These are configured rate limits. Remaining capacity in the current minute is not reported here.',
            ),
            if (_projectId.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _load('', ''),
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Change project'),
                ),
              ),
            if (_loading)
              const InfoNote('Checking your provider…', icon: Icons.refresh_rounded)
            else if (res?.error != null) ...[
              InfoNote(res!.error!),
              const SizedBox(height: 8),
              PrimaryButton(
                label: 'Try again',
                icon: Icons.refresh_rounded,
                onPressed: () => _load(_projectId, _projectName),
              ),
            ] else if (selecting)
              res!.projects.isEmpty
                  ? const EmptyBox(
                      icon: Icons.info_outline_rounded,
                      title: 'No entries',
                      subtitle: 'This account did not return any matching limits.',
                    )
                  : SurfaceCard(
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      child: Column(
                        children: [
                          for (var i = 0; i < res.projects.length; i++) ...[
                            if (i > 0) Divider(height: 1, color: p.border),
                            InkWell(
                              onTap: () => _load(res.projects[i].id, res.projects[i].name),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            res.projects[i].name,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15.5,
                                              color: p.ink,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            res.projects[i].id,
                                            style: TextStyle(fontSize: 12.5, color: p.muted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(Icons.chevron_right_rounded, color: p.muted),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
            else if (res!.groups.isEmpty)
              const EmptyBox(
                icon: Icons.info_outline_rounded,
                title: 'No entries',
                subtitle: 'This account did not return any matching limits.',
              )
            else
              for (final g in res.groups)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.name,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: p.ink,
                          ),
                        ),
                        if (g.models.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(g.models, style: TextStyle(fontSize: 13, color: p.muted)),
                        ],
                        const SizedBox(height: 8),
                        for (final l in g.limits) DataRowItem(l[0], l[1]),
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
