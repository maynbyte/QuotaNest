part of 'main.dart';

class FormFieldLabel extends StatelessWidget {
  final String text;
  const FormFieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.ink),
      ),
    );
  }
}

class PickerPage extends StatefulWidget {
  final QuotaStore store;
  final bool initialApi;

  const PickerPage({super.key, required this.store, this.initialApi = false});

  @override
  State<PickerPage> createState() => _PickerPageState();
}

class _PickerPageState extends State<PickerPage> {
  late bool _apiMode = widget.initialApi;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Add provider')),
      body: CenteredBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageHeading(title: 'How do you use AI?'),
            SegmentToggle(
              leftLabel: 'Subscription',
              rightLabel: 'API account',
              rightSelected: _apiMode,
              onChanged: (v) => setState(() => _apiMode = v),
            ),
            if (!_apiMode) ...[
              Text(
                'Track a consumer plan with Smart Share/Paste or an automatic HTTPS JSON endpoint.',
                style: TextStyle(fontSize: 14, color: p.muted),
              ),
              if (!widget.store.demo) ...[
                const SizedBox(height: 12),
                SecondaryButton(
                  label: 'Smart import from clipboard / text',
                  icon: Icons.content_paste_go_rounded,
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => SmartImportPage(store: widget.store),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ProviderListBox(
                providerIds: personalProviders,
                onTap: (prov) => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ManualTrackerPage(
                      store: widget.store,
                      provider: prov,
                    ),
                  ),
                ),
              ),
            ] else ...[
              Text(
                'Connect directly to a reporting API. Your subscription is tracked separately.',
                style: TextStyle(fontSize: 14, color: p.muted),
              ),
              const SizedBox(height: 14),
              ProviderListBox(
                providerIds: linkedProviders,
                onTap: (prov) => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ApiTrackerPage(
                      store: widget.store,
                      provider: prov,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ManualTrackerPage extends StatefulWidget {
  final QuotaStore store;
  final String provider;
  final Tracker? existing;
  final bool initialFeedMode;

  const ManualTrackerPage({
    super.key,
    required this.store,
    required this.provider,
    this.existing,
    this.initialFeedMode = false,
  });

  @override
  State<ManualTrackerPage> createState() => _ManualTrackerPageState();
}

class _ManualTrackerPageState extends State<ManualTrackerPage> {
  late bool _feedMode = widget.initialFeedMode;
  late String _unit = widget.existing?.unit ?? 'percent';
  String _mode = 'used';
  late String _cycle = widget.existing?.cycle ?? 'none';
  DateTime? _nextDateTime;
  late bool _withToken = widget.existing?.hasToken ?? false;
  bool _connecting = false;
  String _status = '';

  late final TextEditingController _labelCtrl;
  late final TextEditingController _limitCtrl;
  late final TextEditingController _usedCtrl;
  late final TextEditingController _feedUrlCtrl;
  late final TextEditingController _feedKeyCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _labelCtrl = TextEditingController(text: e?.label ?? '');
    _limitCtrl = TextEditingController(
      text: (e != null && e.unit != 'percent' && e.limit != null)
          ? _plainNum(e.limit!)
          : '',
    );
    _usedCtrl = TextEditingController(text: e != null ? _plainNum(e.used) : '');
    _feedUrlCtrl = TextEditingController(text: e?.feedUrl ?? '');
    _feedKeyCtrl = TextEditingController(text: e?.feedKey ?? '');
    if (e != null && e.next > 0) {
      _nextDateTime = DateTime.fromMillisecondsSinceEpoch(e.next);
    }
  }

  String _plainNum(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toString();

  @override
  void dispose() {
    _labelCtrl.dispose();
    _limitCtrl.dispose();
    _usedCtrl.dispose();
    _feedUrlCtrl.dispose();
    _feedKeyCtrl.dispose();
    super.dispose();
  }

  void _onCycleChanged(String cycle) {
    setState(() {
      _cycle = cycle;
      if (cycle != 'none') {
        final now = DateTime.now();
        if (cycle == 'monthly') {
          _nextDateTime = DateTime(now.year, now.month + 1, 1);
        } else if (cycle == 'weekly') {
          _nextDateTime = DateTime(now.year, now.month, now.day + 7);
        } else if (cycle == 'daily') {
          _nextDateTime = DateTime(now.year, now.month, now.day + 1);
        } else {
          _nextDateTime = now.add(const Duration(hours: 5));
        }
      }
    });
  }

  Future<void> _pickDateTime() async {
    final base = _nextDateTime ?? DateTime.now().add(const Duration(hours: 5));
    final date = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
    );
    if (time == null || !mounted) return;
    setState(() {
      _nextDateTime = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _saveManual() async {
    try {
      await widget.store.saveManual(
        existing: widget.existing,
        provider: widget.provider,
        label: _labelCtrl.text,
        unit: _unit,
        limitText: _limitCtrl.text,
        mode: _mode,
        usedText: _usedCtrl.text,
        cycle: _cycle,
        nextDateTime: _nextDateTime,
      );
      if (!mounted) return;
      if (widget.existing != null) {
        Navigator.of(context).pop();
        showToast(context, 'Changes saved');
      } else {
        Navigator.of(context).popUntil((route) => route.isFirst);
        showToast(context, 'Tracker added');
      }
    } on FormatException catch (e) {
      showToast(context, e.message);
    }
  }

  Future<void> _connectFeed({bool forceTokenPrompt = false}) async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _status = 'Checking auto-sync endpoint…';
    });
    final res = await widget.store.connectFeed(
      existing: widget.existing,
      provider: widget.provider,
      label: _labelCtrl.text,
      feedUrl: _feedUrlCtrl.text,
      feedKey: _feedKeyCtrl.text,
      withToken: _withToken,
      forceTokenPrompt: forceTokenPrompt,
    );
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _status = (res.error == null || res.error == 'cancel') ? '' : res.error!;
    });
    if (res.error != null) {
      if (res.error != 'cancel') showToast(context, res.error!);
      return;
    }
    if (widget.existing != null) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    showToast(context, 'Auto-sync connected');
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final spec = providers[widget.provider]!;
    final isEdit = widget.existing != null;

    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit tracker' : 'Track a subscription')),
      body: CenteredBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentToggle(
              leftLabel: 'Manual / Smart',
              rightLabel: 'Auto-sync URL',
              rightSelected: _feedMode,
              onChanged: (v) {
                if (!_connecting) setState(() => _feedMode = v);
              },
            ),
            if (_feedMode) ...[
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ProviderLogo(widget.provider),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                spec.name,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: p.ink,
                                ),
                              ),
                              Text(
                                'Automatic JSON sync',
                                style: TextStyle(color: p.muted, fontSize: 13.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Poll your own HTTPS JSON endpoint every 5 minutes while open and on resume, just like an API account.',
                      style: TextStyle(fontSize: 13.5, color: p.muted),
                    ),
                    DashboardLinkButton(provider: widget.provider, store: widget.store),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FormFieldLabel(
                widget.provider == 'custom' ? 'Provider name' : 'Limit label (optional)',
              ),
              TextField(
                key: const Key('feed-label-field'),
                controller: _labelCtrl,
                enabled: !_connecting,
                maxLength: 40,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: widget.provider == 'custom'
                      ? 'e.g. My AI'
                      : 'e.g. 5-hour limit or Weekly',
                ),
              ),
              const SizedBox(height: 14),
              const FormFieldLabel('HTTPS JSON endpoint URL'),
              TextField(
                key: const Key('feed-url-field'),
                controller: _feedUrlCtrl,
                enabled: !_connecting,
                keyboardType: TextInputType.url,
                maxLength: 2048,
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: 'https://your-host.example/quota.json',
                ),
              ),
              const SizedBox(height: 14),
              const FormFieldLabel('Entry key (optional)'),
              TextField(
                key: const Key('feed-key-field'),
                controller: _feedKeyCtrl,
                enabled: !_connecting,
                maxLength: 60,
                decoration: const InputDecoration(
                  counterText: '',
                  hintText: 'e.g. codex-5h (for multi-tracker JSON)',
                ),
              ),
              const SizedBox(height: 14),
              const FormFieldLabel('Endpoint authentication'),
              DropdownButtonFormField<bool>(
                key: const Key('feed-auth-field'),
                isExpanded: true,
                initialValue: _withToken,
                items: const [
                  DropdownMenuItem(
                    value: false,
                    child: Text('No token', overflow: TextOverflow.ellipsis),
                  ),
                  DropdownMenuItem(
                    value: true,
                    child: Text(
                      'Bearer token (Keystore encrypted)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: _connecting ? null : (v) => setState(() => _withToken = v ?? false),
              ),
              const SizedBox(height: 10),
              Text(
                'Expected JSON object (or array under "trackers"):',
                style: TextStyle(fontSize: 13, color: p.muted),
              ),
              Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: p.card,
                  border: Border.all(color: p.border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '{"used":42,"limit":100,"unit":"percent","cycle":"five","resets_at":"2026-12-27T18:00:00Z"}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    color: p.ink,
                  ),
                ),
              ),
              const InfoNote(
                'Optional Bearer tokens are encrypted with Android Keystore and sent only to your HTTPS endpoint.',
                icon: Icons.lock_outline_rounded,
              ),
              const SizedBox(height: 8),
              PrimaryButton(
                label: (isEdit && widget.existing!.isFeed) ? 'Save & sync' : 'Connect & sync',
                icon: (isEdit && widget.existing!.isFeed)
                    ? Icons.check_rounded
                    : Icons.link_rounded,
                onPressed: _connecting ? null : () => _connectFeed(),
              ),
              if (isEdit && widget.existing!.isFeed && widget.existing!.hasToken) ...[
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Replace Bearer token',
                  icon: Icons.lock_outline_rounded,
                  onPressed: _connecting ? null : () => _connectFeed(forceTokenPrompt: true),
                ),
              ],
              if (_status.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(_status, style: TextStyle(fontSize: 13, color: p.muted)),
              ],
            ] else ...[
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ProviderLogo(widget.provider),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                spec.name,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: p.ink,
                                ),
                              ),
                              Text(
                                'Manual or Smart paste',
                                style: TextStyle(color: p.muted, fontSize: 13.5),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(spec.guide, style: TextStyle(fontSize: 13.5, color: p.muted)),
                    DashboardLinkButton(provider: widget.provider, store: widget.store),
                    if (!widget.store.demo)
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => SmartImportPage(
                              store: widget.store,
                              fallbackProvider: widget.provider,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.content_paste_go_rounded, size: 17),
                        label: const Text('Smart import from clipboard / text'),
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FormFieldLabel(widget.provider == 'custom' ? 'Provider name' : 'Limit label'),
              TextField(
                key: const Key('manual-label-field'),
                controller: _labelCtrl,
                maxLength: 40,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: widget.provider == 'custom'
                      ? 'e.g. My AI'
                      : 'e.g. 5-hour limit or Weekly',
                ),
              ),
              const SizedBox(height: 14),
              const FormFieldLabel('Measure usage in'),
              DropdownButtonFormField<String>(
                key: const Key('manual-unit-field'),
                isExpanded: true,
                initialValue: _unit,
                items: [
                  for (final e in units.entries)
                    DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  if (v == null || v == _unit) return;
                  setState(() {
                    _unit = v;
                    _usedCtrl.clear();
                    _limitCtrl.clear();
                  });
                },
              ),
              if (_unit != 'percent') ...[
                const SizedBox(height: 14),
                const FormFieldLabel('Limit (optional)'),
                TextField(
                  key: const Key('manual-limit-field'),
                  controller: _limitCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(hintText: 'No fixed limit'),
                ),
              ],
              const SizedBox(height: 14),
              const FormFieldLabel('Value shown by provider'),
              DropdownButtonFormField<String>(
                key: const Key('manual-mode-field'),
                isExpanded: true,
                initialValue: _mode,
                items: const [
                  DropdownMenuItem(
                    value: 'used',
                    child: Text('Used', overflow: TextOverflow.ellipsis),
                  ),
                  DropdownMenuItem(
                    value: 'left',
                    child: Text('Remaining', overflow: TextOverflow.ellipsis),
                  ),
                ],
                onChanged: (v) => setState(() => _mode = v ?? 'used'),
              ),
              const SizedBox(height: 14),
              const FormFieldLabel('Current amount'),
              TextField(
                key: const Key('manual-used-field'),
                controller: _usedCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                maxLength: 80,
                decoration: const InputDecoration(counterText: '', hintText: '0'),
              ),
              if (_unit == 'percent')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'You can also paste a single value like “74% left”.',
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                ),
              const SizedBox(height: 14),
              const FormFieldLabel('Reset schedule'),
              DropdownButtonFormField<String>(
                key: const Key('manual-cycle-field'),
                isExpanded: true,
                initialValue: _cycle,
                items: [
                  for (final e in cycles.entries)
                    DropdownMenuItem(
                      value: e.key,
                      child: Text(e.value, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => _onCycleChanged(v ?? 'none'),
              ),
              if (_cycle != 'none') ...[
                const SizedBox(height: 14),
                const FormFieldLabel('Next reset · Device time'),
                InkWell(
                  borderRadius: BorderRadius.circular(13),
                  onTap: _pickDateTime,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      suffixIcon: Icon(Icons.calendar_today_outlined, size: 19),
                    ),
                    child: Text(
                      _nextDateTime != null
                          ? formatStamp(_nextDateTime!.millisecondsSinceEpoch)
                          : 'Choose date and time',
                      style: TextStyle(color: p.ink, fontSize: 15),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Use the time from your provider. Scheduled resets set local usage to zero. Choose One time for a window that restarts with your first prompt.',
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              PrimaryButton(
                label: isEdit ? 'Save changes' : 'Add tracker',
                icon: Icons.check_rounded,
                onPressed: _saveManual,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ApiTrackerPage extends StatefulWidget {
  final QuotaStore store;
  final String provider;
  final Tracker? existing;

  const ApiTrackerPage({
    super.key,
    required this.store,
    required this.provider,
    this.existing,
  });

  @override
  State<ApiTrackerPage> createState() => _ApiTrackerPageState();
}

class _ApiTrackerPageState extends State<ApiTrackerPage> {
  late final TextEditingController _labelCtrl;
  late final TextEditingController _limitCtrl;
  bool _connecting = false;
  String _status = '';

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _labelCtrl = TextEditingController(text: e?.label ?? '');
    _limitCtrl = TextEditingController(
      text: (e != null && e.limit != null) ? e.limit!.toInt().toString() : '',
    );
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _limitCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveMeta() async {
    try {
      await widget.store.saveApiMeta(
        tracker: widget.existing!,
        label: _labelCtrl.text,
        limitText: _limitCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      showToast(context, 'Changes saved');
    } on FormatException catch (e) {
      showToast(context, e.message);
    }
  }

  Future<void> _connect({required bool oauth}) async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _status = 'Waiting for a secure connection…';
    });
    final res = await widget.store.connectApi(
      existing: widget.existing,
      provider: widget.provider,
      label: _labelCtrl.text,
      limitText: _limitCtrl.text,
      oauth: oauth,
    );
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _status = (res.error == null || res.error == 'cancel') ? '' : res.error!;
    });
    if (res.error != null) {
      if (res.error != 'cancel') showToast(context, res.error!);
      return;
    }
    if (widget.existing != null) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    showToast(context, 'Account connected');
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final spec = providers[widget.provider]!;
    final isEdit = widget.existing != null;
    final tokenApi = isApiTokens(widget.provider);

    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit connection' : 'Connect account')),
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
                      ProviderLogo(widget.provider),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              spec.name,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: p.ink,
                              ),
                            ),
                            Text(
                              'API reporting',
                              style: TextStyle(color: p.muted, fontSize: 13.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(spec.guide, style: TextStyle(fontSize: 13.5, color: p.muted)),
                  DashboardLinkButton(provider: widget.provider, store: widget.store),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const FormFieldLabel('Account label (optional)'),
            TextField(
              key: const Key('api-label-field'),
              controller: _labelCtrl,
              enabled: !_connecting,
              maxLength: 40,
              decoration: const InputDecoration(counterText: '', hintText: 'e.g. Personal'),
            ),
            if (tokenApi) ...[
              const SizedBox(height: 14),
              const FormFieldLabel('Monthly token budget (optional)'),
              TextField(
                key: const Key('api-limit-field'),
                controller: _limitCtrl,
                enabled: !_connecting,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(hintText: 'e.g. 1000000'),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'A personal target for the UTC calendar month. It does not change or enforce your API rate limit.',
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (isEdit) ...[
              PrimaryButton(
                label: 'Save changes',
                icon: Icons.check_rounded,
                onPressed: _connecting ? null : _saveMeta,
              ),
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Replace API key',
                icon: Icons.lock_outline_rounded,
                onPressed: _connecting ? null : () => _connect(oauth: false),
              ),
            ] else ...[
              const InfoNote(
                'The app encrypts keys with Android Keystore and contacts only the selected provider. It refreshes while open.',
                icon: Icons.lock_outline_rounded,
              ),
              if (widget.provider == 'router') ...[
                const SizedBox(height: 6),
                PrimaryButton(
                  label: 'Sign in with OpenRouter',
                  icon: Icons.open_in_new_rounded,
                  onPressed: _connecting ? null : () => _connect(oauth: true),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Creates a new key that can spend credits. Its usage starts at zero. To see existing spending, use your existing key below.',
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                ),
                SecondaryButton(
                  label: 'Connect with API key',
                  icon: Icons.link_rounded,
                  onPressed: _connecting ? null : () => _connect(oauth: false),
                ),
              ] else ...[
                const SizedBox(height: 6),
                PrimaryButton(
                  label: tokenApi ? 'Connect with admin key' : 'Connect with API key',
                  icon: Icons.link_rounded,
                  onPressed: _connecting ? null : () => _connect(oauth: false),
                ),
              ],
            ],
            if (_status.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_status, style: TextStyle(fontSize: 13, color: p.muted)),
            ],
          ],
        ),
      ),
    );
  }
}

class SmartImportPage extends StatefulWidget {
  final QuotaStore store;
  final String initialText;
  final String targetId;
  final String fallbackProvider;
  final bool fromShare;

  const SmartImportPage({
    super.key,
    required this.store,
    this.initialText = '',
    this.targetId = '',
    this.fallbackProvider = '',
    this.fromShare = false,
  });

  @override
  State<SmartImportPage> createState() => _SmartImportPageState();
}

class _SmartImportPageState extends State<SmartImportPage> {
  late final TextEditingController _textCtrl;
  List<SmartEntry> _entries = [];
  List<ImportChoice> _choices = [];

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.initialText);
    _reparse(widget.initialText);
    if (widget.fromShare) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final n = _entries.length;
        showToast(
          context,
          n > 0
              ? 'Found $n reading${n == 1 ? '' : 's'} from shared text'
              : 'Shared text ready — review below',
        );
      });
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  void _reparse(String text) {
    final parsed = parseSmartText(
      text,
      fallbackProvider: widget.fallbackProvider.isEmpty ? null : widget.fallbackProvider,
    );
    _entries = parsed.entries;
    _choices = widget.store.defaultImportChoices(
      _entries,
      targetId: widget.targetId,
      fallback: widget.fallbackProvider.isNotEmpty
          ? widget.fallbackProvider
          : (parsed.provider ?? ''),
    );
  }

  Future<void> _pasteClipboard() async {
    final clip = await widget.store.readClipboard();
    if (!mounted) return;
    if (clip.trim().isEmpty) {
      showToast(context, 'Clipboard is empty. Copy usage text first or type below.');
      return;
    }
    setState(() {
      _textCtrl.text = clip;
      _reparse(clip);
    });
    showToast(
      context,
      _entries.isNotEmpty
          ? 'Found ${_entries.length} reading${_entries.length == 1 ? '' : 's'}'
          : 'Pasted text — check format',
    );
  }

  Future<void> _apply() async {
    try {
      final result = await widget.store.applyImport(_entries, _choices);
      if (!mounted) return;
      if (result.singleId != null) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => DetailPage(store: widget.store, trackerId: result.singleId!),
          ),
        );
      } else {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
      showToast(
        context,
        result.total == 1 ? 'Usage imported' : 'Imported ${result.total} readings',
      );
    } on FormatException catch (e) {
      showToast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final subs = widget.store.savedRows
        .where((r) => !linkedProviders.contains(r.p))
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Smart import')),
      body: CenteredBody(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Share or paste usage text from ChatGPT, Codex /status, Claude, Gemini, GitHub Copilot, or Cursor. QuotaNest extracts usage and reset times automatically.',
                    style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.45),
                  ),
                  const SizedBox(height: 12),
                  SecondaryButton(
                    label: 'Paste from clipboard',
                    icon: Icons.content_paste_rounded,
                    onPressed: _pasteClipboard,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const FormFieldLabel('Usage text'),
            TextField(
              key: const Key('smart-import-field'),
              controller: _textCtrl,
              minLines: 4,
              maxLines: 8,
              onChanged: (v) => setState(() => _reparse(v)),
              decoration: const InputDecoration(
                hintText:
                    'e.g. 5-hour limit: 64% left (resets in 2h 15m)\nWeekly: 82% left (resets Jan 3 at 09:00)',
              ),
            ),
            const SizedBox(height: 14),
            if (_entries.isEmpty)
              _textCtrl.text.trim().isNotEmpty
                  ? const InfoNote(
                      'No usage percentage, ratio, or currency amount found yet. Include text like "74% left · resets in 2h 15m", "142 / 300 requests", or "\$12 / \$20".',
                    )
                  : Text(
                      'Tip: From any browser or app, select your usage text and choose Share → QuotaNest, or copy it and tap Paste from clipboard.',
                      style: TextStyle(fontSize: 13, color: p.muted),
                    )
            else ...[
              SectionTitle(
                title:
                    'Detected reading${_entries.length == 1 ? '' : 's'} (${_entries.length})',
              ),
              for (var i = 0; i < _entries.length; i++) _entryCard(p, subs, i),
              const SizedBox(height: 8),
              PrimaryButton(
                label: _entries.length > 1
                    ? 'Apply ${_entries.length} updates'
                    : 'Apply update',
                icon: Icons.check_rounded,
                onPressed: _apply,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _entryCard(Palette p, List<Tracker> subs, int index) {
    final e = _entries[index];
    final c = _choices[index];
    Tracker? targetTracker;
    if (c.target != 'new') {
      for (final x in subs) {
        if (x.id == c.target) {
          targetTracker = x;
          break;
        }
      }
    }
    final showProv = targetTracker?.p ?? c.provider;
    final sum = e.unit == 'percent'
        ? '${formatNum(e.used)}% used (${formatNum(roundFixed(100 - e.used, 5))}% left)'
        : '${formatValue(e.used, e.unit)}${e.limit != null ? ' / ${formatValue(e.limit!, e.unit)}' : ''}${e.unit == 'USD' || e.unit == 'CNY' ? '' : ' ${e.unit}'}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ProviderLogo(showProv, size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.label.isNotEmpty ? e.label : providers[showProv]!.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                          color: p.ink,
                        ),
                      ),
                      Text(sum, style: TextStyle(fontSize: 13, color: p.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(flex: 0, child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: TagPill(e.raw),
                )),
              ],
            ),
            const SizedBox(height: 10),
            DataRowItem(
              'Reset',
              e.next > 0
                  ? '${formatStamp(e.next)} (${countdown(e.next)})'
                  : 'Keep existing / None',
            ),
            const SizedBox(height: 10),
            const FormFieldLabel('Apply to'),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: c.target,
              items: [
                for (final x in subs)
                  DropdownMenuItem(
                    value: x.id,
                    child: Text('Update: ${x.fullName}', overflow: TextOverflow.ellipsis),
                  ),
                const DropdownMenuItem(
                  value: 'new',
                  child: Text('Create new tracker', overflow: TextOverflow.ellipsis),
                ),
              ],
              onChanged: (v) => setState(() => c.target = v ?? 'new'),
            ),
            if (c.target == 'new') ...[
              const SizedBox(height: 12),
              const FormFieldLabel('Provider'),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: c.provider,
                items: [
                  for (final k in personalProviders)
                    DropdownMenuItem(
                      value: k,
                      child: Text(providers[k]!.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => c.provider = v ?? 'custom'),
              ),
              const SizedBox(height: 12),
              FormFieldLabel(c.provider == 'custom' ? 'Provider name' : 'Limit label'),
              TextFormField(
                initialValue: c.label,
                maxLength: 40,
                onChanged: (v) => c.label = v,
                decoration: InputDecoration(
                  counterText: '',
                  hintText: c.provider == 'custom'
                      ? 'e.g. My AI'
                      : 'e.g. 5-hour limit or Weekly',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
