// Calendar dates use the device's local timezone, matching the date picker.
enum ReportTimeline { daily, weekly, monthly }

({DateTime start, DateTime end}) reportPeriod(
  ReportTimeline timeline,
  DateTime anchor,
) {
  final start = switch (timeline) {
    ReportTimeline.daily => calendarDay(anchor),
    ReportTimeline.weekly => DateTime(
      anchor.year,
      anchor.month,
      anchor.day - anchor.weekday + 1,
    ),
    ReportTimeline.monthly => DateTime(anchor.year, anchor.month),
  };
  final end = switch (timeline) {
    ReportTimeline.daily => start,
    ReportTimeline.weekly => DateTime(start.year, start.month, start.day + 6),
    ReportTimeline.monthly => DateTime(anchor.year, anchor.month + 1, 0),
  };
  return (start: start, end: end);
}

({DateTime start, DateTime end}) recordedReportDates(
  List<Map<String, dynamic>> conversations, {
  required DateTime fallback,
}) {
  final dates =
      conversations
          .map(
            (c) => DateTime.tryParse(c['created']?.toString() ?? '')?.toLocal(),
          )
          .whereType<DateTime>()
          .map(calendarDay)
          .toList()
        ..sort();
  return dates.isEmpty
      ? (start: calendarDay(fallback), end: calendarDay(fallback))
      : (start: dates.first, end: dates.last);
}

DateTime calendarDay(DateTime date) =>
    DateTime(date.year, date.month, date.day);
String spokenReportDate(DateTime date) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

String reportDate(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class InsightsReport {
  InsightsReport({
    required List<Map<String, dynamic>> conversations,
    required List<Map<String, dynamic>> observations,
    required this.start,
    required this.end,
    required this.timeline,
  }) {
    final until = DateTime(end.year, end.month, end.day + 1);
    this.conversations = conversations.where((c) {
      final created = DateTime.tryParse(c['created']?.toString() ?? '')
          ?.toLocal();
      return created != null &&
          !created.isBefore(calendarDay(start)) &&
          created.isBefore(until);
    }).toList();
    final ids = this.conversations.map((c) => c['id']).toSet();
    events = observations
        .where((e) => ids.contains(e['conversation']))
        .toList();
    final active = events.where((e) => e['excluded'] == 0).toList();
    final sales = active.where((e) => e['kind'] == 'sale').toList();
    stats = {
      'conversations': this.conversations.length,
      'sales': sales.length,
      'amount': sales.fold<num>(
        0,
        (sum, e) => sum + ((e['amount'] as num?) ?? 0),
      ),
      'priced_sales': sales.where((e) => e['amount'] != null).length,
      'praise': active.where((e) => e['kind'] == 'praise').length,
      'stockouts': active.where((e) => e['kind'] == 'stockout').length,
      'requests': active.where((e) => e['kind'] == 'request').length,
      'review': active.where((e) => e['reviewed'] == 0).length,
    };
    final grouped = <String, Map<String, dynamic>>{};
    for (final e in active) {
      final product = grouped.putIfAbsent(
        e['product'],
        () => {
          'name': e['product'],
          'category': e['category'],
          'sale': 0,
          'request': 0,
          'stockout': 0,
          'praise': 0,
          'price_objection': 0,
          'other': 0,
          'amount': 0,
          'evidence': <String>[],
        },
      );
      product[e['kind']] = (product[e['kind']] as int) + 1;
      product['amount'] += (e['amount'] as num?) ?? 0;
      (product['evidence'] as List<String>).add(e['id']);
    }
    products = grouped.values.toList()
      ..sort((a, b) {
        final sales = (b['sale'] as int).compareTo(a['sale'] as int);
        return sales != 0
            ? sales
            : ((b['request'] + b['stockout']) as int).compareTo(
                (a['request'] + a['stockout']) as int,
              );
      });
  }

  final DateTime start, end;
  final ReportTimeline timeline;
  late final List<Map<String, dynamic>> conversations, events, products;
  late final Map<String, dynamic> stats;

  String get dates => '${reportDate(start)} to ${reportDate(end)}';
  String get label => switch (timeline) {
    ReportTimeline.daily => 'Daily',
    ReportTimeline.weekly => 'Weekly',
    ReportTimeline.monthly => 'Monthly',
  };

  DateTime bucket(DateTime date) => switch (timeline) {
    ReportTimeline.daily => calendarDay(date),
    ReportTimeline.weekly => DateTime(
      date.year,
      date.month,
      date.day - date.weekday + 1,
    ),
    ReportTimeline.monthly => DateTime(date.year, date.month),
  };

  String summary(String shop) {
    final dateLabel = calendarDay(start) == calendarDay(end)
        ? spokenReportDate(start)
        : '${spokenReportDate(start)} to ${spokenReportDate(end)}';
    final amount = (stats['amount'] as num).toString().replaceFirst(
      RegExp(r'\.0$'),
      '',
    );
    final lines = <String>['$shop — $label insights', dateLabel, ''];
    if (conversations.isEmpty) {
      lines.add(
        'No conversations captured in this date range. No trend can be inferred.',
      );
    } else {
      lines.addAll([
        '${stats['conversations']} conversations captured with ${stats['sales']} purchase signals.',
        'INR $amount explicitly mentioned across ${stats['priced_sales']} purchase signals. This is not total revenue.',
        '${stats['stockouts']} requests for unavailable products, ${stats['requests']} product enquiries and ${stats['praise']} appreciations.',
        '',
      ]);
      final top = products.where((p) => p['sale'] > 0).firstOrNull;
      if (top != null) {
        lines.add('Most purchase signals: ${top['name']} (${top['sale']}).');
      }
      final missed = products.where((p) => p['stockout'] > 0).toList()
        ..sort(
          (a, b) => (b['stockout'] as int).compareTo(a['stockout'] as int),
        );
      if (missed.isNotEmpty) {
        lines.add(
          '${missed.first['name']} was unavailable in ${missed.first['stockout']} conversations. Consider a small restock.',
        );
      }
      final buckets = <DateTime, List<Map<String, dynamic>>>{};
      for (final c in conversations) {
        final day = bucket(DateTime.parse(c['created']).toLocal());
        buckets.putIfAbsent(day, () => []).add(c);
      }
      if (buckets.length > 1) {
        lines.addAll(['', '$label breakdown']);
        for (final date in buckets.keys.toList()..sort()) {
          final ids = buckets[date]!.map((c) => c['id']).toSet();
          final observations = events.where(
            (e) => ids.contains(e['conversation']) && e['excluded'] == 0,
          );
          final prefix = timeline == ReportTimeline.weekly
              ? 'Week starting '
              : timeline == ReportTimeline.monthly
              ? 'Month starting '
              : '';
          lines.add(
            '$prefix${spokenReportDate(date)}: ${ids.length} conversations, ${observations.where((e) => e['kind'] == 'sale').length} purchase signals, ${observations.where((e) => e['kind'] == 'stockout').length} unavailable-product requests.',
          );
        }
      }
      lines.addAll(['', '${stats['review']} observations await your review.']);
    }
    return lines.join('\n');
  }
}
