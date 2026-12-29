import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quotanest/main.dart';
import 'package:quotanest/model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String savedState = '';
  String mockClipboard = '';
  String? lastFeedUrl;
  bool? lastFeedToken;
  String? lastSyncFeedUrl;
  String? nextConnectRaw;
  String? nextConnectError;
  String? nextSyncRaw;
  String? nextSyncError;
  Map<String, String> rateResponses = {};
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    savedState = '';
    mockClipboard = '';
    lastFeedUrl = null;
    lastFeedToken = null;
    lastSyncFeedUrl = null;
    nextConnectRaw = null;
    nextConnectError = null;
    nextSyncRaw = null;
    nextSyncError = null;
    rateResponses = {};

    messenger.setMockMethodCallHandler(nativeChannel, (call) async {
      final args = call.arguments is Map ? Map<String, dynamic>.from(call.arguments as Map) : <String, dynamic>{};
      switch (call.method) {
        case 'load':
          return savedState;
        case 'save':
          savedState = call.arguments as String? ?? '';
          return true;
        case 'readClipboard':
          return mockClipboard;
        case 'takePendingShare':
          return null;
        case 'open':
        case 'forget':
          return null;
        case 'accept':
        case 'acceptFeed':
          return true;
        case 'connect':
          return {
            if (nextConnectRaw != null) 'raw': nextConnectRaw,
            if (nextConnectError != null) 'error': nextConnectError,
          };
        case 'connectFeed':
          lastFeedUrl = args['url']?.toString();
          lastFeedToken = args['withToken'] == true;
          return {
            if (nextConnectRaw != null) 'raw': nextConnectRaw,
            if (nextConnectError != null) 'error': nextConnectError,
          };
        case 'sync':
          return {
            if (nextSyncRaw != null) 'raw': nextSyncRaw,
            if (nextSyncError != null) 'error': nextSyncError,
          };
        case 'syncFeed':
          lastSyncFeedUrl = args['url']?.toString();
          return {
            if (nextSyncRaw != null) 'raw': nextSyncRaw,
            if (nextSyncError != null) 'error': nextSyncError,
          };
        case 'limits':
          final project = args['project']?.toString() ?? '';
          final raw = rateResponses[project];
          if (raw == null) return {'error': 'No mock rates'};
          return {'raw': raw};
        default:
          return null;
      }
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(nativeChannel, null));

  test('provider reports, rollovers, manual inputs, feeds, and smart import parsing', () {
    final now = DateTime.utc(2026, 12, 27, 12).millisecondsSinceEpoch;
    const month = '2026-12-01';

    Tracker report(String p, List<Map<String, dynamic>> results) => parseReport(
          Tracker(id: 't123456', p: p),
          {
            'month': month,
            'data': [
              {'results': results},
            ],
          },
          now,
        );

    final ai = report('openai', [
      {
        'input_tokens': 200,
        'output_tokens': 50,
        'input_cached_tokens': 100,
        'num_model_requests': 2,
      },
      {'input_tokens': 7, 'output_tokens': 10, 'num_model_requests': 1},
    ]);
    expect(ai.used, 267);
    expect(ai.extra[3][1], '3');
    expect(ai.next, DateTime.utc(2027, 1, 1).millisecondsSinceEpoch);

    final claude = report('anthropic', [
      {
        'uncached_input_tokens': 20,
        'output_tokens': 50,
        'cache_read_input_tokens': 300,
        'cache_creation': {
          'ephemeral_1h_input_tokens': 110,
          'ephemeral_5m_input_tokens': 210,
        },
      },
    ]);
    expect(claude.used, 690);
    expect(() => report('openai', [{}]), throwsFormatException);

    final key = {
      'usage': 100,
      'usage_daily': 5,
      'usage_weekly': 13,
      'usage_monthly': 27,
      'limit_reset': 'weekly',
      'limit': 20,
      'limit_remaining': 7,
    };
    final open = parseReport(Tracker(id: 'r123456', p: 'router'), {'data': key}, now);
    expect(open.used, 13);
    expect(open.next, DateTime.utc(2026, 12, 28).millisecondsSinceEpoch);
    expect(open.ratio, 65);
    expect(advanceTracker(open, open.next + 1), false);
    expect(open.used, 13);

    final uncapped = parseReport(
      Tracker(id: 'r234567', p: 'router'),
      {
        'data': {...key, 'limit': null, 'limit_remaining': null},
      },
      now,
    );
    expect(uncapped.used, 100);
    expect(uncapped.next, 0);
    expect(uncapped.ratio, isNull);

    final balance = parseReport(
      Tracker(id: 'd123456', p: 'deep'),
      {
        'balance_infos': [
          {'currency': 'USD', 'total_balance': '14.235'},
        ],
      },
      now,
    );
    expect(balance.used, 14.235);
    expect(balance.balance, true);
    expect(
      () => parseReport(Tracker(id: 'd123456', p: 'deep'), {'balance_infos': []}, now),
      throwsFormatException,
    );

    final monthly = Tracker(
      id: 'm123456',
      p: 'codex',
      used: 20,
      anchor: 31,
      cycle: 'monthly',
      next: DateTime(2028, 1, 31, 9).millisecondsSinceEpoch,
    );
    advanceTracker(monthly, DateTime(2028, 2, 1).millisecondsSinceEpoch);
    expect(inputTime(monthly.next), '2028-02-29T09:00');
    advanceTracker(monthly, DateTime(2028, 3, 1).millisecondsSinceEpoch);
    expect(inputTime(monthly.next), '2028-03-31T09:00');
    expect(monthly.used, 0);

    final five = Tracker(id: 'f123456', p: 'codex', used: 95, cycle: 'five', next: now);
    advanceTracker(five, now + 10 * 3600000);
    expect(five.next, now + 15 * 3600000);

    final once = Tracker(id: 'o123456', p: 'codex', used: 70, cycle: 'once', next: now);
    expect(advanceTracker(once, now), true);
    expect(once.next, 0);
    expect(advanceTracker(once, now + 5), false);

    expect(readAmount('73% left', 'percent', 'used', 100, 0), 27);
    expect(readAmount('25% used', 'percent', 'left', 100, 0), 25);
    expect(readAmount('1,345', 'tokens', 'add', 2000, 10), 1355);
    expect(() => readAmount('20% 50%', 'percent', 'used', 100, 0), throwsFormatException);
    expect(() => readAmount('-7', 'messages', 'used', 100, 0), throwsFormatException);
    expect(() => readAmount('11.5', 'tokens', 'used', 100, 0), throwsFormatException);
    expect(() => readAmount('14', 'credits', 'left', null, 0), throwsFormatException);

    // Auto-sync JSON feed report tests
    final feedSingle = parseFeedReport(
      Tracker(
        id: 'fd12345',
        p: 'claude',
        label: '5-hour limit',
        feedUrl: 'https://example.com/q.json',
      ),
      {
        'remaining_percent': 36,
        'cycle': 'five',
        'reset_in_seconds': 5400,
        'details': {'Plan': 'Pro'},
      },
      now,
    );
    expect(feedSingle.used, 64);
    expect(feedSingle.limit, 100);
    expect(feedSingle.unit, 'percent');
    expect(feedSingle.cycle, 'five');
    expect(feedSingle.next, now + 5400000);
    expect(feedSingle.extra[0][0], 'Plan');

    final multi = {
      'trackers': [
        {
          'key': 'codex-5h',
          'provider': 'codex',
          'label': '5-hour limit',
          'used': 25,
          'limit': 100,
          'unit': 'percent',
          'resets_at': '2026-12-27T17:00:00Z',
        },
        {
          'key': 'cursor-pro',
          'provider': 'cursor',
          'label': 'Monthly',
          'remaining': 7.5,
          'limit': 20,
          'unit': 'USD',
          'cycle': 'monthly',
          'resets_at': 1798761600,
        },
      ],
    };
    final feedKeyed = parseFeedReport(
      Tracker(
        id: 'fd23456',
        p: 'cursor',
        feedKey: 'cursor-pro',
        feedUrl: 'https://example.com/all.json',
      ),
      multi,
      now,
    );
    expect(feedKeyed.used, 12.5);
    expect(feedKeyed.limit, 20);
    expect(feedKeyed.unit, 'USD');
    expect(feedKeyed.next, 1798761600000);
    expect(
      () => parseFeedReport(
        Tracker(id: 'fd34567', p: 'custom', feedUrl: 'https://example.com/all.json'),
        multi,
        now,
      ),
      throwsFormatException,
    );
    expect(
      () => parseFeedReport(
        Tracker(id: 'fd45678', p: 'codex', feedUrl: 'https://example.com/q.json'),
        {'remaining': 10, 'unit': 'requests'},
        now,
      ),
      throwsFormatException,
    );

    // Smart share/paste parser tests
    const codexText =
        'Codex /status\n5h limit: 64% left (resets in 2h 15m)\nWeekly limit: 82% remaining (resets Jan 3, 2027 at 9:00 AM)';
    final parsedCodex = parseSmartText(codexText, nowMs: now);
    expect(parsedCodex.provider, 'codex');
    expect(parsedCodex.entries.length, 2);
    expect(parsedCodex.entries[0].used, 36);
    expect(parsedCodex.entries[0].label, '5-hour limit');
    expect(parsedCodex.entries[0].next, now + (2 * 60 + 15) * 60000);
    expect(parsedCodex.entries[1].used, 18);
    expect(parsedCodex.entries[1].label, 'Weekly');
    expect(parsedCodex.entries[1].cycle, 'weekly');
    expect(parsedCodex.entries[1].next, greaterThan(now));

    const claudeText =
        'Claude Settings\nCurrent session\n45% used\nResets in 3 hr, 12 min\n\nWeekly limits\n62% used\nResets Thu 4:00 PM';
    final parsedClaude = parseSmartText(claudeText, nowMs: now);
    expect(parsedClaude.provider, 'claude');
    expect(parsedClaude.entries.length, 2);
    expect(parsedClaude.entries[0].used, 45);
    expect(parsedClaude.entries[0].next, now + (3 * 60 + 12) * 60000);
    expect(parsedClaude.entries[1].used, 62);
    expect(parsedClaude.entries[1].next, greaterThan(now));

    const copilotText =
        'GitHub Copilot\nPremium requests\n142 / 300 requests used\nResets on Jan 1, 2027';
    final parsedCopilot = parseSmartText(copilotText, nowMs: now);
    expect(parsedCopilot.provider, 'copilot');
    expect(parsedCopilot.entries.length, 1);
    expect(parsedCopilot.entries[0].used, 142);
    expect(parsedCopilot.entries[0].limit, 300);
    expect(parsedCopilot.entries[0].unit, 'requests');

    const cursorText =
        'Cursor Pro Plan\n\$12.40 / \$20.00 included usage\nResets in 11 days';
    final parsedCursor = parseSmartText(cursorText, nowMs: now);
    expect(parsedCursor.provider, 'cursor');
    expect(parsedCursor.entries[0].used, 12.4);
    expect(parsedCursor.entries[0].limit, 20);
    expect(parsedCursor.entries[0].unit, 'USD');
    expect(parsedCursor.entries[0].next, now + 11 * 86400000);
  });

  Future<QuotaStore> start(WidgetTester t, {double width = 390}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 844);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final store = (await t.runAsync(QuotaStore.open))!;
    await t.pumpWidget(QuotaNestApp(store));
    await t.pumpAndSettle();
    return store;
  }

  Future<void> tapText(WidgetTester t, String text) async {
    final finder = find.text(text).first;
    await t.ensureVisible(finder);
    await t.tap(finder);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('welcome, demo mode, tabs, manual tracker CRUD, and responsive widths', (t) async {
    final store = await start(t, width: 320);
    expect(find.text('QuotaNest'), findsOneWidget);
    expect(find.text('Try demo'), findsOneWidget);

    await tapText(t, 'Try demo');
    expect(store.demo, true);
    expect(store.rows.length, 4);
    expect(find.text('Sample data'), findsOneWidget);

    await tapText(t, 'Resets');
    expect(find.text('Reset schedule'), findsOneWidget);
    await tapText(t, 'Activity');
    expect(find.text('Activity'), findsAtLeastNWidgets(1));
    await tapText(t, 'Overview');

    await tapText(t, 'Exit demo');
    expect(store.demo, false);
    expect(store.rows, isEmpty);

    // Add manual Codex tracker
    await tapText(t, 'Codex');
    await t.enterText(find.byKey(const Key('manual-label-field')), 'Weekly');
    await t.enterText(find.byKey(const Key('manual-used-field')), '74% left');
    await tapText(t, 'Add tracker');
    expect(store.rows.length, 1);
    expect(store.rows.first.used, 26);
    expect(savedState, isNotEmpty);

    // Reopen from persisted state
    final reopened = (await t.runAsync(QuotaStore.open))!;
    expect(reopened.rows.length, 1);
    expect(reopened.rows.first.used, 26);

    // Log usage update
    await tapText(t, 'Codex');
    await tapText(t, 'Update usage');
    await t.enterText(find.byKey(const Key('log-amount-field')), '40');
    await tapText(t, 'Save usage');
    expect(store.rows.first.used, 40);
  });

  testWidgets('API connection, refresh error retention, rate limits, and removal', (t) async {
    final store = await start(t);
    final utcNow = DateTime.now().toUtc();
    final monthStr = '${utcNow.year}-${pad2(utcNow.month)}-01';
    nextConnectRaw = jsonEncode({
      'month': monthStr,
      'data': [
        {
          'results': [
            {'input_tokens': 1200, 'output_tokens': 300, 'num_model_requests': 10},
          ],
        },
      ],
    });

    await tapText(t, 'OpenAI API');
    await t.enterText(find.byKey(const Key('api-limit-field')), '10000');
    await tapText(t, 'Connect with admin key');
    expect(store.rows.length, 1);
    expect(store.rows.first.used, 1500);
    expect(store.rows.first.limit, 10000);

    // Failed refresh retains previous reading and sets error
    nextSyncError = 'Offline';
    await t.tap(find.byTooltip('Refresh connected accounts'));
    await t.pumpAndSettle();
    expect(store.rows.first.used, 1500);
    expect(store.rows.first.error, 'Offline');

    // View model rate limits (projects -> project limits)
    rateResponses = {
      '': jsonEncode({
        'data': [
          {'id': 'proj_abc', 'name': 'Work'},
        ],
      }),
      'proj_abc': jsonEncode({
        'data': [
          {'model': 'Example', 'tpm': 10000, 'rpm': 60},
        ],
      }),
    };
    await tapText(t, 'OpenAI API');
    await tapText(t, 'View model rate limits');
    expect(find.text('Work'), findsOneWidget);
    await tapText(t, 'Work');
    expect(find.text('10,000'), findsOneWidget);

    await t.pageBack();
    await t.pumpAndSettle();
    await tapText(t, 'Disconnect account');
    await tapText(t, 'Remove from phone');
    expect(store.rows, isEmpty);
  });

  testWidgets('smart import clipboard flow and auto-sync URL flow', (t) async {
    final store = await start(t);

    // Smart import from clipboard
    mockClipboard = 'Cursor Pro Plan\n\$12.50 / \$20.00 included usage\nResets in 5 days';
    await tapText(t, 'Smart import');
    await tapText(t, 'Paste from clipboard');
    expect(find.text('Detected reading (1)'), findsOneWidget);
    await tapText(t, 'Apply update');
    expect(store.rows.any((r) => r.p == 'cursor' && r.used == 12.5), true);

    await t.pageBack();
    await t.pumpAndSettle();

    // Auto-sync URL subscription flow
    nextConnectRaw = jsonEncode({
      'trackers': [
        {
          'key': 'claude-5h',
          'remaining_percent': 70,
          'cycle': 'five',
          'reset_in_seconds': 3600,
          'details': {'Plan': 'Max'},
        },
      ],
    });
    await tapText(t, 'Add provider');
    await tapText(t, 'Claude');
    await tapText(t, 'Auto-sync URL');
    await t.enterText(find.byKey(const Key('feed-label-field')), 'Session');
    await t.enterText(
      find.byKey(const Key('feed-url-field')),
      'https://quota.example.com/claude.json',
    );
    await t.enterText(find.byKey(const Key('feed-key-field')), 'claude-5h');
    await tapText(t, 'Connect & sync');
    expect(lastFeedUrl, 'https://quota.example.com/claude.json');
    expect(lastFeedToken, false);
    final claude = store.rows.firstWhere((r) => r.p == 'claude');
    expect(claude.used, 30);
    expect(claude.live, true);

    // Refresh auto-sync subscription
    nextSyncRaw = jsonEncode({
      'trackers': [
        {'key': 'claude-5h', 'remaining_percent': 55, 'cycle': 'five', 'reset_in_seconds': 3000},
      ],
    });
    await tapText(t, 'Claude');
    await tapText(t, 'Refresh now');
    expect(lastSyncFeedUrl, 'https://quota.example.com/claude.json');
    expect(store.rows.firstWhere((r) => r.p == 'claude').used, 45);
  });
}
