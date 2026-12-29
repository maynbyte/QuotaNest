import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const nativeChannel = MethodChannel('quotanest/native');

class ProviderSpec {
  final String id;
  final String name;
  final int colorValue;
  final String guide;
  final String subtitle;
  final bool isApi;

  const ProviderSpec({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.guide,
    required this.subtitle,
    required this.isApi,
  });
}

const Map<String, ProviderSpec> providers = {
  'chat': ProviderSpec(
    id: 'chat',
    name: 'ChatGPT',
    colorValue: 0xFF118368,
    guide:
        'Settings → Usage. Copy the percentage and reset time for the window you want to track.',
    subtitle: 'Session or weekly · Smart paste or JSON sync',
    isApi: false,
  ),
  'codex': ProviderSpec(
    id: 'codex',
    name: 'Codex',
    colorValue: 0xFF4367CE,
    guide:
        'Open the usage dashboard or run /status in Codex. Add separate trackers for short and weekly limits.',
    subtitle: 'Session or weekly · Smart paste or JSON sync',
    isApi: false,
  ),
  'claude': ProviderSpec(
    id: 'claude',
    name: 'Claude',
    colorValue: 0xFFC55B33,
    guide:
        'Settings → Usage. Use a separate tracker for your session and weekly allowance.',
    subtitle: 'Session or weekly · Smart paste or JSON sync',
    isApi: false,
  ),
  'gemini': ProviderSpec(
    id: 'gemini',
    name: 'Gemini',
    colorValue: 0xFF386BD4,
    guide: 'Settings → Usage Limits. Track the short and weekly windows separately.',
    subtitle: 'Session or weekly · Smart paste or JSON sync',
    isApi: false,
  ),
  'antigravity': ProviderSpec(
    id: 'antigravity',
    name: 'Antigravity',
    colorValue: 0xFF6856D6,
    guide: 'Check the quota shown in your editor. Add a tracker for each model group.',
    subtitle: 'Model quotas · Smart paste or JSON sync',
    isApi: false,
  ),
  'copilot': ProviderSpec(
    id: 'copilot',
    name: 'GitHub Copilot',
    colorValue: 0xFF302F45,
    guide: 'Check Billing and licensing for your current allowance.',
    subtitle: 'Credits or requests · Smart paste or JSON sync',
    isApi: false,
  ),
  'cursor': ProviderSpec(
    id: 'cursor',
    name: 'Cursor',
    colorValue: 0xFF40445F,
    guide: 'Check your Cursor dashboard for plan usage and the billing cycle.',
    subtitle: 'Usage or spending · Smart paste or JSON sync',
    isApi: false,
  ),
  'custom': ProviderSpec(
    id: 'custom',
    name: 'Other provider',
    colorValue: 0xFF7555DD,
    guide: 'Use the allowance and reset time shown by your provider.',
    subtitle: 'Set a custom allowance or JSON feed',
    isApi: false,
  ),
  'openai': ProviderSpec(
    id: 'openai',
    name: 'OpenAI API',
    colorValue: 0xFF12866E,
    guide:
        'Organization completions, including cached input. Requires an OpenAI organization admin key. Excludes ChatGPT and Codex subscriptions.',
    subtitle: 'Token usage · Admin key',
    isApi: true,
  ),
  'anthropic': ProviderSpec(
    id: 'anthropic',
    name: 'Anthropic API',
    colorValue: 0xFFCA6536,
    guide:
        'Organization Messages API tokens, including cache reads and writes. Requires a Claude Console admin key. Excludes Claude subscriptions.',
    subtitle: 'Token usage · Admin key',
    isApi: true,
  ),
  'router': ProviderSpec(
    id: 'router',
    name: 'OpenRouter',
    colorValue: 0xFF505B94,
    guide:
        'Spend and credit cap for a single key. Connect the key you already use to see its activity.',
    subtitle: 'Key spending · Sign in or use a key',
    isApi: true,
  ),
  'deep': ProviderSpec(
    id: 'deep',
    name: 'DeepSeek API',
    colorValue: 0xFF2F65DE,
    guide:
        'Available account balance from the DeepSeek API. This report does not include token usage or a reset date.',
    subtitle: 'Balance · API key',
    isApi: true,
  ),
};

const List<String> personalProviders = [
  'chat',
  'codex',
  'claude',
  'gemini',
  'antigravity',
  'copilot',
  'cursor',
  'custom',
];

const List<String> linkedProviders = ['openai', 'anthropic', 'router', 'deep'];

const Map<String, String> cycles = {
  'none': 'No reset',
  'once': 'One time',
  'five': 'Every 5 hours',
  'daily': 'Daily',
  'weekly': 'Weekly',
  'monthly': 'Monthly',
};

const Map<String, String> units = {
  'percent': 'Percent',
  'tokens': 'Tokens',
  'messages': 'Messages',
  'requests': 'Requests',
  'credits': 'Credits',
  'USD': 'USD',
  'CNY': 'CNY',
};

bool isApiTokens(String p) => p == 'openai' || p == 'anthropic';

String pad2(int n) => n.toString().padLeft(2, '0');

String inputTime(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.year}-${pad2(d.month)}-${pad2(d.day)}T${pad2(d.hour)}:${pad2(d.minute)}';
}

const List<String> _monthShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatStamp(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final h24 = d.hour;
  final ampm = h24 >= 12 ? 'PM' : 'AM';
  final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
  return '${_monthShort[d.month - 1]} ${d.day}, $h12:${pad2(d.minute)} $ampm';
}

double parseNumber(dynamic v) {
  double n;
  if (v is num) {
    n = v.toDouble();
  } else if (v is String && v.trim().isNotEmpty) {
    final parsed = double.tryParse(v.trim());
    if (parsed == null) throw const FormatException('Invalid amount');
    n = parsed;
  } else {
    throw const FormatException('Invalid amount');
  }
  if (!n.isFinite || n.abs() > 9007199254740991) {
    throw const FormatException('Invalid amount');
  }
  return n;
}

double roundFixed(double v, int digits) {
  final s = v.toStringAsFixed(digits);
  final parsed = double.parse(s);
  return parsed == 0 ? 0.0 : parsed;
}

String _withCommas(String intPart) {
  final neg = intPart.startsWith('-');
  final digits = neg ? intPart.substring(1) : intPart;
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return neg ? '-$buf' : buf.toString();
}

String formatNum(double v) {
  final clean = v == 0 ? 0.0 : v;
  var fixed = clean.toStringAsFixed(5);
  fixed = fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  if (fixed == '-0') fixed = '0';
  final dot = fixed.indexOf('.');
  if (dot == -1) return _withCommas(fixed);
  return '${_withCommas(fixed.substring(0, dot))}${fixed.substring(dot)}';
}

String formatValue(double v, String unit) {
  if (unit == 'USD' || unit == 'CNY') {
    final clean = v == 0 ? 0.0 : v;
    var fixed = clean.toStringAsFixed(5);
    fixed = fixed.replaceFirst(RegExp(r'0+$'), '');
    final dot = fixed.indexOf('.');
    var intPart = dot == -1 ? fixed : fixed.substring(0, dot);
    var frac = dot == -1 ? '' : fixed.substring(dot + 1);
    while (frac.length < 2) {
      frac = '${frac}0';
    }
    if (intPart == '-0') intPart = '0';
    return '${unit == 'USD' ? '\$' : '¥'}${_withCommas(intPart)}.$frac';
  }
  return '${formatNum(v)}${unit == 'percent' ? '%' : ''}';
}

int nextUtc(String cycle, int nowMs) {
  final d = DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true);
  final midnight = DateTime.utc(d.year, d.month, d.day);
  if (cycle == 'monthly') {
    return DateTime.utc(midnight.year, midnight.month + 1, 1).millisecondsSinceEpoch;
  }
  if (cycle == 'weekly') {
    final daysUntilMonday = 7 - (midnight.weekday - 1);
    return midnight.add(Duration(days: daysUntilMonday)).millisecondsSinceEpoch;
  }
  if (cycle == 'daily') {
    return midnight.add(const Duration(days: 1)).millisecondsSinceEpoch;
  }
  return 0;
}

int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

class Tracker {
  String id;
  String p;
  String label;
  String unit;
  double used;
  double? limit;
  String cycle;
  int next;
  int anchor;
  int updated;
  int lastAttempt;
  bool live;
  bool balance;
  bool reset;
  String error;
  String feedUrl;
  String feedKey;
  bool hasToken;
  List<List<String>> extra;

  Tracker({
    required this.id,
    required this.p,
    this.label = '',
    this.unit = 'percent',
    this.used = 0,
    this.limit,
    this.cycle = 'none',
    this.next = 0,
    this.anchor = 1,
    this.updated = 0,
    this.lastAttempt = 0,
    this.live = false,
    this.balance = false,
    this.reset = false,
    this.error = '',
    this.feedUrl = '',
    this.feedKey = '',
    this.hasToken = false,
    List<List<String>>? extra,
  }) : extra = extra ?? [];

  bool get isFeed => feedUrl.isNotEmpty;
  bool get capped => limit != null;

  double? get ratio {
    if (!capped) return null;
    if (limit == 0) return 100.0;
    return used / limit! * 100.0;
  }

  String get pct {
    final v = ratio;
    if (v == null) return '';
    final shown = v < 100 ? (v * 10).floor() / 10 : (v * 10).round() / 10;
    final clean = shown == shown.truncateToDouble()
        ? shown.toInt().toString()
        : shown.toString();
    return '$clean%';
  }

  String get title =>
      p == 'custom' ? (label.isEmpty ? 'Other provider' : label) : (providers[p]?.name ?? p);

  String get caption {
    if (p == 'custom') return units[unit] ?? unit;
    if (label.isNotEmpty) return label;
    switch (p) {
      case 'router':
        return 'Key spending';
      case 'deep':
        return 'Account balance';
      case 'openai':
      case 'anthropic':
        return 'Monthly tokens';
      default:
        return units[unit] ?? unit;
    }
  }

  String get fullName => p == 'custom' ? title : '$title · $caption';

  bool isStale(int nowMs) => live && next > 0 && next <= nowMs;

  String get summary {
    var t = formatValue(used, unit);
    if (unit == 'percent') return '$t used';
    if (capped) t = '$t / ${formatValue(limit!, unit)}';
    if (unit != 'USD' && unit != 'CNY') t = '$t $unit';
    return balance ? '$t available' : t;
  }

  String get feedHost {
    try {
      return Uri.parse(feedUrl).host;
    } catch (_) {
      return feedUrl;
    }
  }

  Tracker copyWith({
    String? id,
    String? p,
    String? label,
    String? unit,
    double? used,
    Object? limit = _sentinel,
    String? cycle,
    int? next,
    int? anchor,
    int? updated,
    int? lastAttempt,
    bool? live,
    bool? balance,
    bool? reset,
    String? error,
    String? feedUrl,
    String? feedKey,
    bool? hasToken,
    List<List<String>>? extra,
  }) {
    return Tracker(
      id: id ?? this.id,
      p: p ?? this.p,
      label: label ?? this.label,
      unit: unit ?? this.unit,
      used: used ?? this.used,
      limit: identical(limit, _sentinel) ? this.limit : limit as double?,
      cycle: cycle ?? this.cycle,
      next: next ?? this.next,
      anchor: anchor ?? this.anchor,
      updated: updated ?? this.updated,
      lastAttempt: lastAttempt ?? this.lastAttempt,
      live: live ?? this.live,
      balance: balance ?? this.balance,
      reset: reset ?? this.reset,
      error: error ?? this.error,
      feedUrl: feedUrl ?? this.feedUrl,
      feedKey: feedKey ?? this.feedKey,
      hasToken: hasToken ?? this.hasToken,
      extra: extra ?? this.extra.map((e) => List<String>.from(e)).toList(),
    );
  }

  factory Tracker.fromJson(Map<String, dynamic> j) {
    final extraRaw = j['extra'];
    final extraList = <List<String>>[];
    if (extraRaw is List) {
      for (final pair in extraRaw) {
        if (pair is List && pair.length >= 2) {
          extraList.add([pair[0].toString(), pair[1].toString()]);
        }
      }
    }
    return Tracker(
      id: (j['id'] ?? '').toString(),
      p: providers.containsKey(j['p']) ? j['p'].toString() : 'custom',
      label: (j['label'] ?? '').toString(),
      unit: units.containsKey(j['unit']) ? j['unit'].toString() : 'percent',
      used: j['used'] is num ? (j['used'] as num).toDouble() : 0.0,
      limit: j['limit'] is num ? (j['limit'] as num).toDouble() : null,
      cycle: cycles.containsKey(j['cycle']) ? j['cycle'].toString() : 'none',
      next: j['next'] is num ? (j['next'] as num).toInt() : 0,
      anchor: j['anchor'] is num ? (j['anchor'] as num).toInt() : 1,
      updated: j['updated'] is num ? (j['updated'] as num).toInt() : 0,
      lastAttempt: j['lastAttempt'] is num ? (j['lastAttempt'] as num).toInt() : 0,
      live: j['live'] == true,
      balance: j['balance'] == true,
      reset: j['reset'] == true,
      error: (j['error'] ?? '').toString(),
      feedUrl: (j['feedUrl'] ?? '').toString(),
      feedKey: (j['feedKey'] ?? '').toString(),
      hasToken: j['hasToken'] == true,
      extra: extraList,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'p': p,
        'label': label,
        'unit': unit,
        'used': used,
        'limit': limit,
        'cycle': cycle,
        'next': next,
        'anchor': anchor,
        'updated': updated,
        if (lastAttempt > 0) 'lastAttempt': lastAttempt,
        'live': live,
        'balance': balance,
        'reset': reset,
        'error': error,
        'feedUrl': feedUrl,
        'feedKey': feedKey,
        'hasToken': hasToken,
        'extra': extra,
      };
}

const Object _sentinel = Object();

class HistoryEvent {
  final String p;
  final String id;
  final String name;
  final String action;
  final int at;
  final String value;

  const HistoryEvent({
    required this.p,
    required this.id,
    required this.name,
    required this.action,
    required this.at,
    required this.value,
  });

  factory HistoryEvent.fromJson(Map<String, dynamic> j) => HistoryEvent(
        p: providers.containsKey(j['p']) ? j['p'].toString() : 'custom',
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        action: (j['action'] ?? '').toString(),
        at: j['at'] is num ? (j['at'] as num).toInt() : 0,
        value: (j['value'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'p': p,
        'id': id,
        'name': name,
        'action': action,
        'at': at,
        'value': value,
      };
}

bool advanceTracker(Tracker r, int nowMs) {
  if (r.next == 0 || r.next > nowMs || r.live) return false;
  DateTime? d = DateTime.fromMillisecondsSinceEpoch(r.next);
  if (r.cycle == 'five') {
    final steps = 1 + ((nowMs - r.next) ~/ 18000000);
    d = DateTime.fromMillisecondsSinceEpoch(r.next + 18000000 * steps);
  } else if (r.cycle == 'daily' || r.cycle == 'weekly' || r.cycle == 'monthly') {
    var cur = d;
    do {
      if (r.cycle == 'monthly') {
        final nextMonth = cur.month + 1;
        final year = cur.year + (nextMonth > 12 ? 1 : 0);
        final month = nextMonth > 12 ? 1 : nextMonth;
        final anchorDay = r.anchor > 0 ? r.anchor : 1;
        final day = math.min(anchorDay, _daysInMonth(year, month));
        cur = DateTime(
          year,
          month,
          day,
          cur.hour,
          cur.minute,
          cur.second,
          cur.millisecond,
        );
      } else {
        cur = DateTime(
          cur.year,
          cur.month,
          cur.day + (r.cycle == 'weekly' ? 7 : 1),
          cur.hour,
          cur.minute,
          cur.second,
          cur.millisecond,
        );
      }
    } while (cur.millisecondsSinceEpoch <= nowMs);
    d = cur;
  } else {
    r.cycle = 'none';
    d = null;
  }
  r.used = 0;
  r.next = d?.millisecondsSinceEpoch ?? 0;
  r.updated = nowMs;
  r.reset = true;
  return true;
}

Tracker parseReport(Tracker r, Map<String, dynamic> json, int nowMs) {
  var unit = 'tokens';
  var cycle = 'none';
  var next = 0;
  var balance = false;
  var used = 0.0;
  var limit = r.limit;
  final extra = <List<String>>[];

  if (r.p == 'router') {
    final d = json['data'];
    if (d is! Map) throw const FormatException('Invalid OpenRouter report');
    limit = d['limit'] == null ? null : parseNumber(d['limit']);
    unit = 'USD';
    final reset = d['limit_reset'];
    cycle = (reset == 'daily' || reset == 'weekly' || reset == 'monthly')
        ? reset as String
        : 'none';
    next = nextUtc(cycle, nowMs);
    used = limit == null
        ? parseNumber(d['usage'])
        : math.max(0.0, roundFixed(limit - parseNumber(d['limit_remaining']), 7));
    extra.addAll([
      ['Today', formatValue(parseNumber(d['usage_daily']), 'USD')],
      ['This week', formatValue(parseNumber(d['usage_weekly']), 'USD')],
      ['This month', formatValue(parseNumber(d['usage_monthly']), 'USD')],
      ['All time', formatValue(parseNumber(d['usage']), 'USD')],
    ]);
    if (limit == null) {
      next = 0;
      cycle = 'none';
    }
  } else if (r.p == 'deep') {
    final list = json['balance_infos'];
    if (list is! List || list.isEmpty) {
      throw const FormatException('Missing DeepSeek balance');
    }
    final first = list[0];
    if (first is! Map) throw const FormatException('Invalid DeepSeek balance');
    unit = (first['currency'] ?? '').toString();
    if (unit != 'USD' && unit != 'CNY') {
      throw const FormatException('Unsupported DeepSeek currency');
    }
    used = parseNumber(first['total_balance']);
    limit = null;
    balance = true;
    for (final x in list) {
      if (x is Map) {
        final cur = (x['currency'] ?? '').toString();
        extra.add(['$cur balance', formatValue(parseNumber(x['total_balance']), cur)]);
      }
    }
  } else if (r.p == 'openai' || r.p == 'anthropic') {
    final utcNow = DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true);
    final expectedMonth = '${utcNow.year}-${pad2(utcNow.month)}-01';
    final data = json['data'];
    if (data is! List || json['month'] != expectedMonth) {
      throw const FormatException('Invalid usage report');
    }
    var input = 0.0;
    var output = 0.0;
    var cached = 0.0;
    var requests = 0.0;
    for (final bucket in data) {
      if (bucket is! Map || bucket['results'] is! List) {
        throw const FormatException('Invalid usage bucket');
      }
      for (final row in bucket['results'] as List) {
        if (row is! Map) throw const FormatException('Invalid usage row');
        output += parseNumber(row['output_tokens']);
        if (r.p == 'openai') {
          input += parseNumber(row['input_tokens']);
          cached += parseNumber(row['input_cached_tokens'] ?? 0);
          requests += parseNumber(row['num_model_requests']);
        } else {
          final creation = row['cache_creation'] is Map ? row['cache_creation'] as Map : const {};
          final read = parseNumber(row['cache_read_input_tokens'] ?? 0);
          cached += read;
          input += parseNumber(row['uncached_input_tokens']) +
              read +
              parseNumber(creation['ephemeral_1h_input_tokens'] ?? 0) +
              parseNumber(creation['ephemeral_5m_input_tokens'] ?? 0);
        }
      }
    }
    used = input + output;
    extra.addAll([
      ['Total input', formatNum(input)],
      ['Cached reads in input', formatNum(cached)],
      ['Output', formatNum(output)],
    ]);
    if (r.p == 'openai') {
      extra.add(['Requests', formatNum(requests)]);
    }
    cycle = 'monthly';
    next = nextUtc('monthly', nowMs);
  } else {
    throw const FormatException('Unknown provider');
  }

  return r.copyWith(
    updated: nowMs,
    error: '',
    live: true,
    unit: unit,
    limit: limit,
    used: used,
    cycle: cycle,
    next: next,
    balance: balance,
    extra: extra,
    reset: false,
  );
}

String countdown(int targetMs, [int? nowMs]) {
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  if (now >= targetMs) return 'Due now';
  final s = ((targetMs - now) / 1000).ceil();
  final m = s ~/ 60;
  final h = m ~/ 60;
  final d = h ~/ 24;
  if (d > 0) return '${d}d ${pad2(h % 24)}h ${pad2(m % 60)}m';
  if (h > 0) return '${h}h ${pad2(m % 60)}m ${pad2(s % 60)}s';
  return '${m}m ${pad2(s % 60)}s';
}

double readAmount(
  String value,
  String unit,
  String mode,
  double? limit,
  double previous,
) {
  var s = value.trim().replaceAll(',', '');
  var left = mode == 'left';
  if (unit == 'percent') {
    final found = RegExp(
      r'(\d+(?:\.\d+)?)\s*%\s*(left|remaining|used|consumed|available)?',
      caseSensitive: false,
    ).firstMatch(s);
    if (found != null) {
      if (RegExp(r'%').allMatches(s).length > 1) {
        throw const FormatException('Enter one percentage at a time.');
      }
      s = found.group(1)!;
      if (found.group(2) != null) {
        left = RegExp(r'left|remaining|available', caseSensitive: false)
            .hasMatch(found.group(2)!);
      }
    }
  }
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(s)) {
    throw const FormatException('Enter a non-negative number.');
  }
  var n = double.parse(s);
  if (!n.isFinite || n > 1e14) {
    throw const FormatException('Enter a non-negative number.');
  }
  if ((unit == 'tokens' || unit == 'requests' || unit == 'messages') &&
      n != n.truncateToDouble()) {
    throw FormatException('Use a whole number for $unit.');
  }
  if (left && (limit == null || n > limit)) {
    throw const FormatException('Remaining usage must fit within the limit.');
  }
  n = left
      ? limit! - n
      : mode == 'add'
          ? previous + n
          : n;
  if (unit == 'percent' && n > 100) {
    throw const FormatException('Percentage must be between 0 and 100.');
  }
  return roundFixed(n, 6);
}

int parseTimestamp(dynamic v) {
  if (v == null || v == '') return 0;
  if (v is num) {
    final d = v.toDouble();
    if (!d.isFinite || d <= 0) return 0;
    return d < 1e11 ? (d * 1000).round() : d.round();
  }
  final s = v.toString().trim();
  if (RegExp(r'^\d+(\.\d+)?$').hasMatch(s)) {
    final d = double.parse(s);
    if (d <= 0) return 0;
    return d < 1e11 ? (d * 1000).round() : d.round();
  }
  final dt = DateTime.tryParse(s);
  return dt?.millisecondsSinceEpoch ?? 0;
}

Map<String, dynamic> pickFeedItem(Tracker r, dynamic json) {
  if (json == null || (json is! Map && json is! List)) {
    throw const FormatException('Invalid feed JSON.');
  }
  List<dynamic>? list;
  if (json is List) {
    list = json;
  } else if (json is Map) {
    if (json['trackers'] is List) {
      list = json['trackers'] as List;
    } else if (json['items'] is List) {
      list = json['items'] as List;
    } else if (json['windows'] is List) {
      list = json['windows'] as List;
    }
  }
  final key = r.feedKey.trim().toLowerCase();
  if (list != null) {
    if (list.isEmpty) throw const FormatException('Feed contains no trackers.');
    if (key.isNotEmpty) {
      for (final x in list) {
        if (x is Map) {
          final candidates = [x['key'], x['id'], x['name'], x['label']];
          if (candidates.any((v) => (v ?? '').toString().trim().toLowerCase() == key)) {
            return Map<String, dynamic>.from(x);
          }
        }
      }
      throw FormatException('No tracker matched key "${r.feedKey}".');
    }
    final lbl = r.label.trim().toLowerCase();
    if (lbl.isNotEmpty) {
      for (final x in list) {
        if (x is Map) {
          final xLbl = (x['label'] ?? x['name'] ?? x['key'] ?? '').toString().trim().toLowerCase();
          final xProv = (x['provider'] ?? '').toString().toLowerCase();
          if (xLbl == lbl && (xProv.isEmpty || xProv == r.p)) {
            return Map<String, dynamic>.from(x);
          }
        }
      }
    }
    final byProv = list
        .whereType<Map>()
        .where((x) => (x['provider'] ?? '').toString().toLowerCase() == r.p)
        .toList();
    if (byProv.length == 1) return Map<String, dynamic>.from(byProv.first);
    if (list.length == 1 && list.first is Map) {
      return Map<String, dynamic>.from(list.first as Map);
    }
    throw const FormatException('Multiple trackers in feed. Set an entry key in Edit tracker.');
  }

  final map = Map<String, dynamic>.from(json as Map);
  if (key.isNotEmpty) {
    if (map[r.feedKey] is Map) {
      return Map<String, dynamic>.from(map[r.feedKey] as Map);
    }
    for (final entry in map.entries) {
      if (entry.key.toLowerCase() == key && entry.value is Map) {
        return Map<String, dynamic>.from(entry.value as Map);
      }
    }
  }
  return map;
}

Tracker parseFeedReport(Tracker r, dynamic json, int nowMs) {
  final item = pickFeedItem(r, json);
  var unit = item['unit'] != null ? item['unit'].toString().trim() : '';
  if (unit.toLowerCase() == 'usd') {
    unit = 'USD';
  } else if (unit.toLowerCase() == 'cny') {
    unit = 'CNY';
  } else if (unit.isNotEmpty) {
    unit = unit.toLowerCase();
  }
  final hasPct = item['used_percent'] != null ||
      item['percent_used'] != null ||
      item['remaining_percent'] != null ||
      item['percent_left'] != null;
  if (unit.isEmpty) {
    unit = hasPct ? 'percent' : (units.containsKey(r.unit) ? r.unit : 'percent');
  }
  if (!units.containsKey(unit)) {
    throw const FormatException('Unsupported unit in feed.');
  }

  double? limit;
  if (item.containsKey('limit')) {
    limit = item['limit'] == null ? null : parseNumber(item['limit']);
  } else {
    limit = unit == 'percent' ? 100.0 : r.limit;
  }
  if (limit != null && limit < 0) {
    throw const FormatException('Limit cannot be negative.');
  }

  double used;
  if (item['used_percent'] != null || item['percent_used'] != null) {
    used = parseNumber(item['used_percent'] ?? item['percent_used']);
    limit = 100.0;
    unit = 'percent';
  } else if (item['remaining_percent'] != null || item['percent_left'] != null) {
    final rem = parseNumber(item['remaining_percent'] ?? item['percent_left']);
    if (rem < 0 || rem > 100) {
      throw const FormatException('Remaining percent must be between 0 and 100.');
    }
    used = roundFixed(100 - rem, 6);
    limit = 100.0;
    unit = 'percent';
  } else if (item['used'] != null) {
    used = parseNumber(item['used']);
  } else if (item['remaining'] != null || item['left'] != null) {
    final rem = parseNumber(item['remaining'] ?? item['left']);
    if (limit == null) {
      throw const FormatException('Feed with remaining value must include limit.');
    }
    used = roundFixed(limit - rem, 6);
  } else {
    throw const FormatException(
      'Feed entry must include used, remaining, used_percent, or remaining_percent.',
    );
  }

  if (used < 0) throw const FormatException('Usage cannot be negative.');
  if (unit == 'percent' && used > 100) {
    throw const FormatException('Percent usage must be between 0 and 100.');
  }

  var next = parseTimestamp(
    item['resets_at'] ?? item['reset_at'] ?? item['next_reset'] ?? item['next'],
  );
  if (next == 0 && (item['reset_in_seconds'] != null || item['resets_in_seconds'] != null)) {
    final sec = parseNumber(item['reset_in_seconds'] ?? item['resets_in_seconds']);
    if (sec > 0) next = (nowMs + sec * 1000).round();
  }

  var cycle = item['cycle'] != null
      ? item['cycle'].toString().trim().toLowerCase()
      : (r.cycle.isNotEmpty ? r.cycle : 'none');
  if (!cycles.containsKey(cycle)) cycle = next > 0 ? 'once' : 'none';
  if (next > 0 && cycle == 'none') cycle = 'once';

  final extra = <List<String>>[];
  if (item['extra'] is List) {
    for (final pair in item['extra'] as List) {
      if (pair is List && pair.length >= 2) {
        extra.add([pair[0].toString(), pair[1].toString()]);
      }
    }
  } else if (item['details'] is Map) {
    for (final entry in (item['details'] as Map).entries) {
      if (entry.value != null && entry.value.toString().isNotEmpty) {
        extra.add([entry.key.toString(), entry.value.toString()]);
      }
    }
  }

  var label = r.label;
  if (label.isEmpty && item['label'] is String && (item['label'] as String).trim().isNotEmpty) {
    final s = (item['label'] as String).trim();
    label = s.length > 40 ? s.substring(0, 40) : s;
  }

  return r.copyWith(
    label: label,
    updated: nowMs,
    error: '',
    live: true,
    unit: unit,
    limit: limit,
    used: roundFixed(used, 6),
    cycle: cycle,
    next: next,
    anchor: next > 0 ? DateTime.fromMillisecondsSinceEpoch(next).day : (r.anchor > 0 ? r.anchor : 1),
    extra: extra,
    balance: item['balance'] == true,
    reset: false,
  );
}

String? detectProvider(String text) {
  final t = text.toLowerCase();
  if (RegExp(r'\bcodex\b|chatgpt\.com/codex').hasMatch(t)) return 'codex';
  if (RegExp(r'\bchatgpt\b|chatgpt\.com').hasMatch(t)) return 'chat';
  if (RegExp(r'\bclaude\b|claude\.ai').hasMatch(t)) return 'claude';
  if (RegExp(r'\bgemini\b|gemini\.google\.com').hasMatch(t)) return 'gemini';
  if (RegExp(r'\bantigravity\b').hasMatch(t)) return 'antigravity';
  if (RegExp(r'\bcopilot\b|github\.com/settings/billing').hasMatch(t)) return 'copilot';
  if (RegExp(r'\bcursor\b|cursor\.com').hasMatch(t)) return 'cursor';
  return null;
}

DateTime? _applyClock(DateTime base, String hStr, String? mStr, String? ampm) {
  var hh = int.tryParse(hStr) ?? 99;
  final mm = int.tryParse(mStr ?? '0') ?? 99;
  if (ampm != null && ampm.isNotEmpty) {
    final ap = ampm.toLowerCase();
    if (ap == 'pm' && hh < 12) hh += 12;
    if (ap == 'am' && hh == 12) hh = 0;
  }
  if (hh > 23 || mm > 59) return null;
  return DateTime(base.year, base.month, base.day, hh, mm);
}

int parseResetText(String text, int nowMs) {
  final iso = RegExp(
    r'\b(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2})?(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)\b',
    caseSensitive: false,
  ).firstMatch(text);
  if (iso != null) {
    final dt = DateTime.tryParse(iso.group(1)!);
    if (dt != null) return dt.millisecondsSinceEpoch;
  }

  final rel = RegExp(
    r'(?:resets?|renews?|refreshes?)\s+(?:in\s+)?(?:(\d+)\s*(?:days?|d)\b(?:,\s*|\s+and\s+|\s+)?)?(?:(\d+)\s*(?:hours?|hrs?|h)\b(?:,\s*|\s+and\s+|\s+)?)?(?:(\d+)\s*(?:minutes?|mins?|m)\b)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (rel != null && (rel.group(1) != null || rel.group(2) != null || rel.group(3) != null)) {
    final days = int.tryParse(rel.group(1) ?? '0') ?? 0;
    final hrs = int.tryParse(rel.group(2) ?? '0') ?? 0;
    final mins = int.tryParse(rel.group(3) ?? '0') ?? 0;
    final ms = ((days * 24 + hrs) * 60 + mins) * 60000;
    if (ms > 0) return nowMs + ms;
  }

  const months = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };
  final md = RegExp(
    r'(?:resets?|renews?|refreshes?)\s+(?:on\s+)?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(\d{1,2})(?:,?\s*(\d{4}))?(?:\s+(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (md != null) {
    final base = DateTime.fromMillisecondsSinceEpoch(nowMs);
    final mon = months[md.group(1)!.toLowerCase().substring(0, 3)]!;
    final day = int.parse(md.group(2)!);
    final yr = md.group(3) != null ? int.parse(md.group(3)!) : base.year;
    var d = DateTime(yr, mon, day);
    if (md.group(4) != null) {
      d = _applyClock(d, md.group(4)!, md.group(5), md.group(6)) ?? d;
    }
    if (md.group(3) == null && d.millisecondsSinceEpoch <= nowMs) {
      d = DateTime(yr + 1, d.month, d.day, d.hour, d.minute);
    }
    if (d.millisecondsSinceEpoch > nowMs) return d.millisecondsSinceEpoch;
  }

  const days = {
    'mon': DateTime.monday,
    'tue': DateTime.tuesday,
    'wed': DateTime.wednesday,
    'thu': DateTime.thursday,
    'fri': DateTime.friday,
    'sat': DateTime.saturday,
    'sun': DateTime.sunday,
  };
  final wd = RegExp(
    r'(?:resets?|renews?|refreshes?)\s+(?:on\s+)?(sun|mon|tue|wed|thu|fri|sat)[a-z]*(?:\s+(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?)?',
    caseSensitive: false,
  ).firstMatch(text);
  if (wd != null) {
    final base = DateTime.fromMillisecondsSinceEpoch(nowMs);
    final target = days[wd.group(1)!.toLowerCase().substring(0, 3)]!;
    final diff = (target - base.weekday + 7) % 7;
    var d = DateTime(base.year, base.month, base.day + diff);
    if (wd.group(2) != null) {
      d = _applyClock(d, wd.group(2)!, wd.group(3), wd.group(4)) ?? d;
    }
    if (d.millisecondsSinceEpoch <= nowMs) {
      d = DateTime(d.year, d.month, d.day + 7, d.hour, d.minute);
    }
    return d.millisecondsSinceEpoch;
  }

  final tm = RegExp(
    r'(?:resets?|renews?|refreshes?)\s+(?:(today|tomorrow)\s+)?(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b',
    caseSensitive: false,
  ).firstMatch(text);
  if (tm != null && (tm.group(3) != null || tm.group(4) != null || tm.group(1) != null)) {
    final base = DateTime.fromMillisecondsSinceEpoch(nowMs);
    final isTomorrow = tm.group(1)?.toLowerCase() == 'tomorrow';
    final dayBase = DateTime(base.year, base.month, base.day + (isTomorrow ? 1 : 0));
    var d = _applyClock(dayBase, tm.group(2)!, tm.group(3), tm.group(4));
    if (d != null) {
      if (d.millisecondsSinceEpoch <= nowMs && !isTomorrow) {
        d = DateTime(d.year, d.month, d.day + 1, d.hour, d.minute);
      }
      if (d.millisecondsSinceEpoch > nowMs) return d.millisecondsSinceEpoch;
    }
  }
  return 0;
}

({String label, String cycle}) inferLabelAndCycle(String chunk, String unit, int next) {
  final t = chunk.toLowerCase();
  if (RegExp(r'\b5[\s-]?h(?:our|r)?\b|five[\s-]?hour').hasMatch(t)) {
    return (label: '5-hour limit', cycle: 'five');
  }
  if (RegExp(r'\bweekly\b|7[\s-]?day').hasMatch(t)) {
    return (label: 'Weekly', cycle: 'weekly');
  }
  if (RegExp(r'\bcurrent session\b|\bsession\b').hasMatch(t)) {
    return (label: 'Session', cycle: 'once');
  }
  if (RegExp(r'\bpremium requests?\b').hasMatch(t)) {
    return (label: 'Premium requests', cycle: 'monthly');
  }
  if (RegExp(r'\bfast requests?\b').hasMatch(t)) {
    return (label: 'Fast requests', cycle: 'monthly');
  }
  if (RegExp(r'\bdaily\b|24[\s-]?h(?:our|r)?').hasMatch(t)) {
    return (label: 'Daily', cycle: 'daily');
  }
  if (RegExp(r'\bmonthly\b|billing|included usage').hasMatch(t)) {
    return (label: 'Monthly', cycle: 'monthly');
  }
  return (
    label: (unit == 'USD' || unit == 'CNY') ? 'Monthly spend' : '',
    cycle: next > 0 ? 'once' : 'none',
  );
}

class SmartEntry {
  final String? p;
  final String label;
  final String unit;
  final double used;
  final double? limit;
  final String cycle;
  final int next;
  final int anchor;
  final String raw;

  const SmartEntry({
    required this.p,
    required this.label,
    required this.unit,
    required this.used,
    required this.limit,
    required this.cycle,
    required this.next,
    required this.anchor,
    required this.raw,
  });
}

class SmartParseResult {
  final String? provider;
  final List<SmartEntry> entries;

  const SmartParseResult({required this.provider, required this.entries});
}

SmartEntry? parseMetricChunk(String chunk, int nowMs, String? provider) {
  var unit = '';
  double? used;
  double? limit;
  var matched = '';

  final curr = RegExp(
    r'([$¥])\s*(\d[\d,]*(?:\.\d+)?)\s*(?:/|of)\s*([$¥])?\s*(\d[\d,]*(?:\.\d+)?)(?:\s*(left|remaining|available|used|spent|consumed))?',
    caseSensitive: false,
  ).firstMatch(chunk);
  if (curr != null) {
    unit = curr.group(1) == '¥' ? 'CNY' : 'USD';
    final a = parseNumber(curr.group(2)!.replaceAll(',', ''));
    final b = parseNumber(curr.group(4)!.replaceAll(',', ''));
    final isLeft = curr.group(5) != null &&
        RegExp(r'left|remaining|available', caseSensitive: false).hasMatch(curr.group(5)!);
    limit = b;
    used = isLeft ? math.max(0.0, roundFixed(b - a, 6)) : a;
    matched = curr.group(0)!.trim();
  }

  if (used == null) {
    final ratioMatch = RegExp(
      r'\b(\d[\d,]*(?:\.\d+)?)\s*(?:/|of)\s*(\d[\d,]*(?:\.\d+)?)\s*(?:included\s+|fast\s+|premium\s+)?(tokens?|messages?|requests?|credits?)\b(?:\s*(left|remaining|available|used|consumed))?',
      caseSensitive: false,
    ).firstMatch(chunk);
    if (ratioMatch != null) {
      final uRaw = ratioMatch.group(3)!.toLowerCase();
      unit = uRaw.startsWith('token')
          ? 'tokens'
          : uRaw.startsWith('message')
              ? 'messages'
              : uRaw.startsWith('request')
                  ? 'requests'
                  : 'credits';
      final a = parseNumber(ratioMatch.group(1)!.replaceAll(',', ''));
      final b = parseNumber(ratioMatch.group(2)!.replaceAll(',', ''));
      final isLeft = ratioMatch.group(4) != null &&
          RegExp(r'left|remaining|available', caseSensitive: false).hasMatch(ratioMatch.group(4)!);
      limit = b;
      used = isLeft ? math.max(0.0, roundFixed(b - a, 6)) : a;
      matched = ratioMatch.group(0)!.trim();
    }
  }

  if (used == null) {
    final pctAfter = RegExp(
      r'(\d+(?:\.\d+)?)\s*%\s*(left|remaining|available|used|consumed)?',
      caseSensitive: false,
    ).firstMatch(chunk);
    if (pctAfter != null) {
      final val = parseNumber(pctAfter.group(1)!);
      if (val >= 0 && val <= 100) {
        final before = chunk.substring(math.max(0, pctAfter.start - 24), pctAfter.start);
        final isLeft = pctAfter.group(2) != null
            ? RegExp(r'left|remaining|available', caseSensitive: false)
                .hasMatch(pctAfter.group(2)!)
            : RegExp(r'\b(left|remaining|available)\b\s*[:\-]?\s*$', caseSensitive: false)
                .hasMatch(before);
        unit = 'percent';
        limit = 100.0;
        used = isLeft ? roundFixed(100 - val, 6) : val;
        matched = pctAfter.group(0)!.trim();
      }
    }
  }

  if (used == null) return null;
  final next = parseResetText(chunk, nowMs);
  final meta = inferLabelAndCycle(chunk, unit, next);
  return SmartEntry(
    p: detectProvider(chunk) ?? provider,
    label: meta.label,
    unit: unit,
    used: used,
    limit: limit,
    cycle: next > 0 ? meta.cycle : 'none',
    next: next,
    anchor: next > 0 ? DateTime.fromMillisecondsSinceEpoch(next).day : 1,
    raw: matched,
  );
}

SmartParseResult parseSmartText(String text, {int? nowMs, String? fallbackProvider}) {
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  final clean = text
      .replaceAll(RegExp(r'\r\n?'), '\n')
      .replaceAll('\u00a0', ' ')
      .trim();
  if (clean.isEmpty) {
    return SmartParseResult(provider: fallbackProvider, entries: const []);
  }
  final provider = detectProvider(clean) ?? fallbackProvider;
  final lines = clean.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final metricRe = RegExp(
    r'([$¥]\s*\d[\d,]*(?:\.\d+)?\s*(?:/|of)\s*[$¥]?\s*\d[\d,]*(?:\.\d+)?|\b\d[\d,]*(?:\.\d+)?\s*(?:/|of)\s*\d[\d,]*(?:\.\d+)?\s*(?:included\s+|fast\s+|premium\s+)?(?:tokens?|messages?|requests?|credits?)\b|\d+(?:\.\d+)?\s*%)',
    caseSensitive: false,
  );
  final headerRe = RegExp(
    r'^(?:current\s+session|session|5[\s-]?h(?:our|r)?\b|five[\s-]?hour|weekly\b|daily\b|monthly\b|premium\s+requests?\b|fast\s+requests?\b|all\s+models\b|sonnet\b|opus\b|pro\s+plan\b)',
    caseSensitive: false,
  );

  final chunks = <String>[];
  var cur = <String>[];
  var hasMetric = false;
  for (final line in lines) {
    final lineHasMetric = metricRe.hasMatch(line);
    final lineIsHeader = headerRe.hasMatch(line);
    if (hasMetric && (lineHasMetric || lineIsHeader)) {
      chunks.add(cur.join(' · '));
      cur = [line];
      hasMetric = lineHasMetric;
    } else {
      cur.add(line);
      if (lineHasMetric) hasMetric = true;
    }
  }
  if (cur.isNotEmpty) chunks.add(cur.join(' · '));

  final entries = <SmartEntry>[];
  for (final chunk in chunks) {
    final parsed = parseMetricChunk(chunk, now, provider);
    if (parsed != null) entries.add(parsed);
  }
  return SmartParseResult(provider: provider, entries: entries);
}

class ImportChoice {
  String target;
  String provider;
  String label;

  ImportChoice({
    required this.target,
    required this.provider,
    required this.label,
  });
}

class RateProject {
  final String id;
  final String name;

  const RateProject({required this.id, required this.name});
}

class RateGroup {
  final String name;
  final String models;
  final List<List<String>> limits;

  const RateGroup({
    required this.name,
    this.models = '',
    required this.limits,
  });
}

class RateResponse {
  final List<RateProject> projects;
  final List<RateGroup> groups;
  final String? error;

  const RateResponse({
    this.projects = const [],
    this.groups = const [],
    this.error,
  });
}

final math.Random _rng = math.Random();

String generateId() {
  final ts = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
  final tail = List.generate(7, (_) => chars[_rng.nextInt(chars.length)]).join();
  return '$ts$tail';
}

class QuotaStore extends ChangeNotifier {
  final List<Tracker> _dbRows = [];
  final List<HistoryEvent> _dbHistory = [];
  List<Tracker> _demoRows = [];
  List<HistoryEvent> _demoHistory = [];

  bool demo = false;
  bool dark = false;
  final Set<String> busy = {};
  void Function(String text)? onIncomingShare;

  List<Tracker> get rows => demo ? _demoRows : _dbRows;
  List<HistoryEvent> get history => demo ? _demoHistory : _dbHistory;
  List<Tracker> get savedRows => _dbRows;

  static Future<QuotaStore> open() async {
    final store = QuotaStore();
    try {
      final raw = await nativeChannel.invokeMethod<String>('load');
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final rowsRaw = decoded['rows'];
          if (rowsRaw is List) {
            for (final item in rowsRaw) {
              if (item is Map) {
                store._dbRows.add(Tracker.fromJson(Map<String, dynamic>.from(item)));
              }
            }
          }
          final histRaw = decoded['history'];
          if (histRaw is List) {
            for (final item in histRaw) {
              if (item is Map) {
                store._dbHistory.add(HistoryEvent.fromJson(Map<String, dynamic>.from(item)));
              }
            }
          }
          store.dark = decoded['dark'] == true;
        }
      }
    } catch (_) {
      // Start empty if preferences are unreadable or uninitialized.
    }
    store.rollover();
    return store;
  }

  Future<String?> takePendingShare() async {
    try {
      return await nativeChannel.invokeMethod<String>('takePendingShare');
    } catch (_) {
      return null;
    }
  }

  Tracker? byId(String id) {
    for (final r in rows) {
      if (r.id == id) return r;
    }
    return null;
  }

  List<Tracker> upcoming([int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final list = rows.where((r) => r.next > now).toList();
    list.sort((a, b) => a.next.compareTo(b.next));
    return list;
  }

  List<Tracker> dueLive([int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return rows.where((r) => r.isStale(now)).toList();
  }

  Future<bool> persist() async {
    if (demo) return true;
    final payload = jsonEncode({
      'rows': _dbRows.map((e) => e.toJson()).toList(),
      'history': _dbHistory.map((e) => e.toJson()).toList(),
      'dark': dark,
    });
    try {
      final ok = await nativeChannel.invokeMethod<bool>('save', payload);
      return ok ?? true;
    } catch (_) {
      return false;
    }
  }

  void _record(Tracker r, String action, {bool forceSaved = false}) {
    final target = (demo && !forceSaved) ? _demoHistory : _dbHistory;
    target.insert(
      0,
      HistoryEvent(
        p: r.p,
        id: r.id,
        name: r.fullName,
        action: action,
        at: DateTime.now().millisecondsSinceEpoch,
        value: r.summary,
      ),
    );
    if (target.length > 240) {
      target.removeRange(240, target.length);
    }
  }

  Future<void> toggleDark() async {
    dark = !dark;
    notifyListeners();
    await persist();
  }

  bool rollover([int? nowMs]) {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    var changed = false;
    for (final r in rows) {
      if (advanceTracker(r, now)) {
        _record(r, 'Scheduled reset');
        changed = true;
      }
    }
    if (changed) {
      persist();
      notifyListeners();
    }
    return changed;
  }

  void startDemo() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _demoRows = [];
    _demoHistory = [];
    demo = true;
    const samples = [
      ('codex', '5-hour limit', 64.0, 100.0, 'percent', 'once', 2.31),
      ('claude', 'Weekly', 82.0, 100.0, 'percent', 'weekly', 57.0),
      ('gemini', 'Session', 35.0, 100.0, 'percent', 'once', 4.6),
      ('custom', 'Token budget', 148200.0, 300000.0, 'tokens', 'monthly', 130.0),
    ];
    for (final s in samples) {
      final next = now + (s.$7 * 3600000).round();
      final r = Tracker(
        id: generateId(),
        p: s.$1,
        label: s.$2,
        used: s.$3,
        limit: s.$4,
        unit: s.$5,
        cycle: s.$6,
        next: next,
        anchor: DateTime.fromMillisecondsSinceEpoch(next).day,
        updated: now,
        live: false,
      );
      _demoRows.add(r);
      _record(r, 'Sample reading');
    }
    notifyListeners();
  }

  void endDemo() {
    demo = false;
    _demoRows = [];
    _demoHistory = [];
    rollover();
    notifyListeners();
  }

  Future<Tracker> saveManual({
    Tracker? existing,
    required String provider,
    required String label,
    required String unit,
    required String limitText,
    required String mode,
    required String usedText,
    required String cycle,
    required DateTime? nextDateTime,
  }) async {
    final trimmedLabel = label.trim();
    if (trimmedLabel.isEmpty && provider == 'custom') {
      throw const FormatException('Enter the name of your provider.');
    }
    double? limit;
    if (unit == 'percent') {
      limit = 100.0;
    } else if (limitText.trim().isNotEmpty) {
      final parsedLimit = readAmount(limitText.trim(), unit, 'used', null, 0);
      if (parsedLimit <= 0) {
        throw const FormatException('Enter a positive limit or leave the limit blank.');
      }
      limit = parsedLimit;
    }
    final used = readAmount(
      usedText.trim().isEmpty ? '0' : usedText.trim(),
      unit,
      mode,
      limit,
      0,
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    final next = cycle == 'none' ? 0 : (nextDateTime?.millisecondsSinceEpoch ?? 0);
    if (cycle != 'none' && next <= now) {
      throw const FormatException('Choose a future reset date and time.');
    }
    final wasFeed = existing != null && existing.isFeed;
    final anchor = (existing != null && existing.next == next)
        ? existing.anchor
        : (next > 0 ? DateTime.fromMillisecondsSinceEpoch(next).day : 1);
    final updated = Tracker(
      id: existing?.id ?? generateId(),
      p: provider,
      label: trimmedLabel,
      unit: unit,
      limit: limit,
      used: used,
      next: next,
      cycle: cycle,
      anchor: anchor,
      updated: now,
      live: false,
      feedUrl: '',
      feedKey: '',
      hasToken: false,
      error: '',
      extra: [],
    );
    if (wasFeed) {
      await forgetCredential(existing.id, existing.p);
    }
    if (existing != null) {
      final idx = rows.indexWhere((x) => x.id == existing.id);
      if (idx != -1) rows[idx] = updated;
    } else {
      rows.add(updated);
    }
    _record(updated, existing != null ? 'Edited tracker' : 'Added tracker');
    await persist();
    notifyListeners();
    return updated;
  }

  Future<bool> logUsage({
    required Tracker tracker,
    required String mode,
    required String valueText,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (advanceTracker(tracker, now)) {
      _record(tracker, 'Scheduled reset');
      await persist();
      notifyListeners();
      return false;
    }
    tracker.used = readAmount(valueText, tracker.unit, mode, tracker.limit, tracker.used);
    tracker.reset = false;
    tracker.updated = now;
    _record(tracker, 'Updated');
    await persist();
    notifyListeners();
    return true;
  }

  Future<void> saveApiMeta({
    required Tracker tracker,
    required String label,
    required String limitText,
  }) async {
    double? limit = tracker.limit;
    if (isApiTokens(tracker.p)) {
      if (limitText.trim().isEmpty) {
        limit = null;
      } else {
        final v = readAmount(limitText.trim(), 'tokens', 'used', null, 0);
        if (v <= 0) {
          throw const FormatException('Enter a positive limit or leave the limit blank.');
        }
        limit = v;
      }
    }
    tracker.label = label.trim();
    tracker.limit = limit;
    _record(tracker, 'Edited tracker');
    await persist();
    notifyListeners();
  }

  Future<({Tracker? tracker, String? error})> connectApi({
    Tracker? existing,
    required String provider,
    required String label,
    required String limitText,
    required bool oauth,
  }) async {
    if (demo) return (tracker: null, error: 'Exit demo first.');
    if (existing != null && busy.contains(existing.id)) {
      return (tracker: null, error: 'Wait for the current refresh to finish.');
    }
    double? limit = existing?.limit;
    if (isApiTokens(provider)) {
      if (limitText.trim().isEmpty) {
        limit = null;
      } else {
        try {
          final v = readAmount(limitText.trim(), 'tokens', 'used', null, 0);
          if (v <= 0) {
            return (tracker: null, error: 'Enter a positive limit or leave the limit blank.');
          }
          limit = v;
        } on FormatException catch (e) {
          return (tracker: null, error: e.message);
        }
      }
    }
    final candidate = (existing ?? Tracker(id: generateId(), p: provider, live: true)).copyWith(
      label: label.trim(),
      limit: limit,
      live: true,
    );
    final res = await nativeChannel.invokeMethod<Map<Object?, Object?>>('connect', {
      'id': candidate.id,
      'provider': candidate.p,
      'oauth': oauth,
    });
    final err = res?['error']?.toString() ?? '';
    final raw = res?['raw']?.toString();
    if (err.isNotEmpty) return (tracker: null, error: err);
    if (raw == null || raw.isEmpty) {
      return (tracker: null, error: 'Report format not recognized. Last reading kept.');
    }
    Tracker fresh;
    try {
      final parsed = jsonDecode(raw);
      if (parsed is! Map) throw const FormatException();
      fresh = parseReport(
        candidate,
        Map<String, dynamic>.from(parsed),
        DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {
      return (tracker: null, error: 'Report format not recognized. Last reading kept.');
    }
    final accepted = await nativeChannel.invokeMethod<bool>('accept', {
      'id': candidate.id,
      'provider': candidate.p,
    });
    if (accepted != true) {
      return (tracker: null, error: 'Could not save the encrypted credential.');
    }
    if (existing != null) {
      final idx = _dbRows.indexWhere((x) => x.id == existing.id);
      if (idx != -1) _dbRows[idx] = fresh;
    } else {
      _dbRows.add(fresh);
    }
    _record(fresh, existing != null ? 'Reconnected' : 'Connected', forceSaved: true);
    await persist();
    notifyListeners();
    return (tracker: fresh, error: null);
  }

  Future<({Tracker? tracker, String? error})> connectFeed({
    Tracker? existing,
    required String provider,
    required String label,
    required String feedUrl,
    required String feedKey,
    required bool withToken,
    bool forceTokenPrompt = false,
  }) async {
    if (demo) return (tracker: null, error: 'Exit demo first.');
    if (existing != null && busy.contains(existing.id)) {
      return (tracker: null, error: 'Wait for the current refresh to finish.');
    }
    final trimmedLabel = label.trim();
    final trimmedUrl = feedUrl.trim();
    final trimmedKey = feedKey.trim();
    if (trimmedLabel.isEmpty && provider == 'custom') {
      return (tracker: null, error: 'Enter the name of your provider.');
    }
    if (!RegExp(r'^https://\S+$', caseSensitive: false).hasMatch(trimmedUrl)) {
      return (tracker: null, error: 'Enter a valid HTTPS endpoint URL without spaces.');
    }
    final candidate = (existing ??
            Tracker(
              id: generateId(),
              p: provider,
              unit: 'percent',
              limit: 100.0,
              used: 0.0,
              cycle: 'none',
              next: 0,
            ))
        .copyWith(
      label: trimmedLabel,
      feedUrl: trimmedUrl,
      feedKey: trimmedKey,
      hasToken: withToken,
      live: true,
      error: '',
    );
    final keepToken = withToken && !forceTokenPrompt && existing != null && existing.hasToken;
    final Map<Object?, Object?>? res;
    if (keepToken) {
      res = await nativeChannel.invokeMethod<Map<Object?, Object?>>('syncFeed', {
        'id': candidate.id,
        'url': candidate.feedUrl,
        'hasToken': true,
      });
    } else {
      res = await nativeChannel.invokeMethod<Map<Object?, Object?>>('connectFeed', {
        'id': candidate.id,
        'url': candidate.feedUrl,
        'withToken': withToken,
      });
    }
    final err = res?['error']?.toString() ?? '';
    final raw = res?['raw']?.toString();
    if (err.isNotEmpty) return (tracker: null, error: err);
    if (raw == null || raw.isEmpty) {
      return (tracker: null, error: 'Endpoint did not return valid JSON.');
    }
    Tracker fresh;
    try {
      fresh = parseFeedReport(candidate, jsonDecode(raw), DateTime.now().millisecondsSinceEpoch);
    } on FormatException catch (e) {
      return (tracker: null, error: e.message);
    } catch (_) {
      return (tracker: null, error: 'Report format not recognized. Last reading kept.');
    }
    if (!keepToken) {
      final accepted = await nativeChannel.invokeMethod<bool>('acceptFeed', {
        'id': candidate.id,
        'hasToken': withToken,
      });
      if (accepted != true) {
        return (tracker: null, error: 'Could not save the encrypted credential.');
      }
    }
    if (existing != null) {
      final idx = _dbRows.indexWhere((x) => x.id == existing.id);
      if (idx != -1) _dbRows[idx] = fresh;
    } else {
      _dbRows.add(fresh);
    }
    _record(
      fresh,
      existing != null ? 'Reconnected' : 'Auto-sync connected',
      forceSaved: true,
    );
    await persist();
    notifyListeners();
    return (tracker: fresh, error: null);
  }

  Future<String?> syncTracker(Tracker r) async {
    if (!r.live || busy.contains(r.id) || demo) return null;
    busy.add(r.id);
    notifyListeners();
    try {
      final Map<Object?, Object?>? res;
      if (r.isFeed) {
        res = await nativeChannel.invokeMethod<Map<Object?, Object?>>('syncFeed', {
          'id': r.id,
          'url': r.feedUrl,
          'hasToken': r.hasToken,
        });
      } else {
        res = await nativeChannel.invokeMethod<Map<Object?, Object?>>('sync', {
          'id': r.id,
          'provider': r.p,
        });
      }
      var err = res?['error']?.toString() ?? '';
      final raw = res?['raw']?.toString();
      Tracker? fresh;
      if (err.isEmpty) {
        try {
          if (raw == null || raw.isEmpty) throw const FormatException();
          final decoded = jsonDecode(raw);
          fresh = r.isFeed
              ? parseFeedReport(r, decoded, DateTime.now().millisecondsSinceEpoch)
              : parseReport(
                  r,
                  Map<String, dynamic>.from(decoded as Map),
                  DateTime.now().millisecondsSinceEpoch,
                );
        } on FormatException catch (e) {
          err = r.isFeed && e.message.isNotEmpty
              ? e.message
              : 'Report format not recognized. Last reading kept.';
        } catch (_) {
          err = 'Report format not recognized. Last reading kept.';
        }
      }
      final idx = _dbRows.indexWhere((x) => x.id == r.id);
      if (idx == -1) return null;
      final current = _dbRows[idx];
      final attemptAt = DateTime.now().millisecondsSinceEpoch;
      if (err.isNotEmpty) {
        current.lastAttempt = attemptAt;
        current.error = err;
      } else if (fresh != null) {
        fresh.lastAttempt = attemptAt;
        if (current.used != fresh.used ||
            current.limit != fresh.limit ||
            current.next != fresh.next) {
          _record(fresh, 'Synced usage', forceSaved: true);
        }
        _dbRows[idx] = fresh;
      }
      await persist();
      return err.isEmpty ? null : err;
    } finally {
      busy.remove(r.id);
      notifyListeners();
    }
  }

  Future<String?> syncAll({bool force = false}) async {
    if (demo) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    final targets = _dbRows.where((r) {
      if (!r.live) return false;
      if (force) return true;
      final sinceAttempt = now - (r.lastAttempt > 0 ? r.lastAttempt : r.updated);
      if (sinceAttempt > 300000) return true;
      if (r.isStale(now) && now - r.lastAttempt > 300000) return true;
      return false;
    }).toList();
    if (targets.isEmpty) return null;
    await Future.wait(targets.map(syncTracker));
    return _dbRows.any((x) => x.error.isNotEmpty)
        ? 'Some providers need attention'
        : 'Usage refreshed';
  }

  Future<RateResponse> loadRates(Tracker r, String project) async {
    try {
      final res = await nativeChannel.invokeMethod<Map<Object?, Object?>>('limits', {
        'id': r.id,
        'provider': r.p,
        'project': project,
      });
      final err = res?['error']?.toString() ?? '';
      if (err.isNotEmpty) return RateResponse(error: err);
      final raw = res?['raw']?.toString() ?? '';
      final decoded = jsonDecode(raw);
      if (decoded is! Map || decoded['data'] is! List) {
        return const RateResponse(error: 'This rate limit report could not be read.');
      }
      final list = decoded['data'] as List;
      if (r.p == 'openai') {
        if (project.isEmpty) {
          final projects = <RateProject>[];
          for (final x in list) {
            if (x is Map) {
              projects.add(RateProject(
                id: (x['id'] ?? '').toString(),
                name: (x['name'] ?? '').toString(),
              ));
            }
          }
          return RateResponse(projects: projects);
        }
        final groups = <RateGroup>[];
        for (final x in list) {
          if (x is Map) {
            groups.add(RateGroup(
              name: (x['model'] ?? '').toString(),
              limits: [
                ['Tokens / min', formatNum(parseNumber(x['tpm']))],
                ['Requests / min', formatNum(parseNumber(x['rpm']))],
              ],
            ));
          }
        }
        return RateResponse(groups: groups);
      } else {
        final groups = <RateGroup>[];
        for (final x in list) {
          if (x is Map && x['group'] is Map && x['group']['type'] == 'model_group') {
            final group = x['group'] as Map;
            final models = (x['models'] is List)
                ? (x['models'] as List).map((m) => m.toString()).join(', ')
                : '';
            final limits = <List<String>>[];
            if (x['limits'] is List) {
              for (final l in x['limits'] as List) {
                if (l is Map) {
                  limits.add([
                    (l['type'] ?? '').toString().replaceAll('_', ' '),
                    formatNum(parseNumber(l['value'])),
                  ]);
                }
              }
            }
            groups.add(RateGroup(
              name: (group['display_name'] ?? group['type'] ?? '').toString(),
              models: models,
              limits: limits,
            ));
          }
        }
        return RateResponse(groups: groups);
      }
    } catch (_) {
      return const RateResponse(error: 'This rate limit report could not be read.');
    }
  }

  List<ImportChoice> defaultImportChoices(
    List<SmartEntry> entries, {
    String targetId = '',
    String fallback = '',
  }) {
    final subs = _dbRows.where((r) => !linkedProviders.contains(r.p)).toList();
    final usedIds = <String>{};
    return List.generate(entries.length, (idx) {
      final e = entries[idx];
      var target = 'new';
      if (targetId.isNotEmpty && idx == 0 && subs.any((x) => x.id == targetId)) {
        target = targetId;
        usedIds.add(targetId);
      } else {
        final p = e.p ?? (fallback.isEmpty ? null : fallback);
        final lbl = e.label.toLowerCase();
        Tracker? hit;
        if (lbl.isNotEmpty) {
          for (final x in subs) {
            if (!usedIds.contains(x.id) &&
                (p == null || x.p == p) &&
                x.label.toLowerCase() == lbl) {
              hit = x;
              break;
            }
          }
        }
        if (hit == null && p != null && entries.length == 1) {
          final sameProv = subs.where((x) => !usedIds.contains(x.id) && x.p == p).toList();
          if (sameProv.length == 1) hit = sameProv.first;
        }
        if (hit != null) {
          target = hit.id;
          usedIds.add(hit.id);
        }
      }
      final prov = e.p ?? (fallback.isNotEmpty ? fallback : 'custom');
      return ImportChoice(
        target: target,
        provider: personalProviders.contains(prov) ? prov : 'custom',
        label: e.label.isNotEmpty ? e.label : (prov == 'custom' ? 'Subscription' : ''),
      );
    });
  }

  Future<({int total, String? singleId})> applyImport(
    List<SmartEntry> entries,
    List<ImportChoice> choices,
  ) async {
    if (entries.isEmpty) {
      throw const FormatException('Paste or share usage text first.');
    }
    if (demo) endDemo();
    final now = DateTime.now().millisecondsSinceEpoch;
    String? lastId;
    var total = 0;
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      final c = i < choices.length
          ? choices[i]
          : ImportChoice(target: 'new', provider: e.p ?? 'custom', label: e.label);
      Tracker? existing;
      if (c.target != 'new') {
        for (final x in _dbRows) {
          if (x.id == c.target) {
            existing = x;
            break;
          }
        }
      }
      if (existing != null) {
        existing.unit = e.unit;
        existing.limit = e.limit;
        existing.used = e.used;
        if (e.next > now) {
          existing.next = e.next;
          existing.cycle = e.cycle != 'none'
              ? e.cycle
              : (existing.cycle != 'none' ? existing.cycle : 'once');
          existing.anchor = DateTime.fromMillisecondsSinceEpoch(e.next).day;
        }
        existing.updated = now;
        existing.reset = false;
        existing.error = '';
        _record(existing, 'Imported usage', forceSaved: true);
        lastId = existing.id;
        total++;
      } else {
        final prov = personalProviders.contains(c.provider) ? c.provider : 'custom';
        var lbl = c.label.trim();
        if (lbl.length > 40) lbl = lbl.substring(0, 40);
        if (lbl.isEmpty && prov == 'custom') lbl = 'Subscription';
        final row = Tracker(
          id: generateId(),
          p: prov,
          label: lbl,
          unit: e.unit,
          limit: e.limit,
          used: e.used,
          next: e.next > now ? e.next : 0,
          cycle: e.next > now ? (e.cycle != 'none' ? e.cycle : 'once') : 'none',
          anchor: e.next > now ? DateTime.fromMillisecondsSinceEpoch(e.next).day : 1,
          updated: now,
          live: false,
        );
        _dbRows.add(row);
        _record(row, 'Imported tracker', forceSaved: true);
        lastId = row.id;
        total++;
      }
    }
    await persist();
    notifyListeners();
    return (total: total, singleId: total == 1 ? lastId : null);
  }

  Future<void> removeTracker(Tracker r) async {
    if (!demo && (r.live || r.isFeed)) {
      await forgetCredential(r.id, r.p);
    }
    rows.removeWhere((x) => x.id == r.id);
    history.removeWhere((x) => x.id == r.id);
    if (demo && rows.isEmpty) {
      endDemo();
      return;
    }
    await persist();
    notifyListeners();
  }

  Future<void> forgetCredential(String id, String provider) async {
    try {
      await nativeChannel.invokeMethod<void>('forget', {'id': id, 'provider': provider});
    } catch (_) {}
  }

  Future<void> openDashboard(String provider) async {
    try {
      await nativeChannel.invokeMethod<void>('open', provider);
    } catch (_) {}
  }

  Future<String> readClipboard() async {
    try {
      return await nativeChannel.invokeMethod<String>('readClipboard') ?? '';
    } catch (_) {
      return '';
    }
  }
}
