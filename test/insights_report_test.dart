import 'package:flutter_test/flutter_test.dart';
import 'package:kirana_saathi/insights_report.dart';

void main() {
  test(
    'Switching monthly, weekly and daily keeps the selected reference date',
    () {
      final anchor = DateTime(2026, 11, 29);
      expect(
        reportPeriod(ReportTimeline.monthly, anchor).end,
        DateTime(2026, 11, 30),
      );
      expect(
        reportPeriod(ReportTimeline.weekly, anchor).start,
        DateTime(2026, 11, 23),
      );
      expect(reportPeriod(ReportTimeline.daily, anchor).start, anchor);
      expect(reportPeriod(ReportTimeline.daily, anchor).end, anchor);
    },
  );
  test('All dates includes older conversations and Python UTC timestamps', () {
    final conversations = <Map<String, dynamic>>[
      {'id': 'old', 'created': DateTime(2025, 2, 1).toIso8601String()},
      {'id': 'new', 'created': '2026-11-29T08:24:55.814450+00:00'},
    ];
    final dates = recordedReportDates(
      conversations,
      fallback: DateTime(2026, 11, 30),
    );
    final report = InsightsReport(
      conversations: conversations,
      observations: [
        {
          'id': 'sale',
          'conversation': 'old',
          'kind': 'sale',
          'product': 'Milk',
          'category': 'Dairy',
          'amount': 60,
          'excluded': 0,
          'reviewed': 0,
        },
      ],
      start: dates.start,
      end: dates.end,
      timeline: ReportTimeline.daily,
    );
    expect(report.stats['conversations'], 2);
    expect(report.stats['sales'], 1);
    expect(report.stats['amount'], 60);
    expect(report.products.single['sale'], 1);
  });
  test('Empty shop has a usable default date range', () {
    final dates = recordedReportDates([], fallback: DateTime(2026, 11, 29, 20));
    expect(dates.start, DateTime(2026, 11, 29));
    expect(dates.end, dates.start);
  });
  final conversations = [
    {
      'id': 'before',
      'created': DateTime(2026, 11, 22, 23, 59).toIso8601String(),
    },
    {
      'id': 'first',
      'created': DateTime(2026, 11, 23).toUtc().toIso8601String(),
    },
    {
      'id': 'last',
      'created': DateTime(2026, 11, 29, 23, 59).toUtc().toIso8601String(),
    },
    {'id': 'after', 'created': DateTime(2026, 11, 30).toIso8601String()},
    {'id': 'bad', 'created': 'invalid'},
  ];
  Map<String, dynamic> event(
    String id,
    String conversation,
    String kind, {
    int excluded = 0,
    num? amount,
  }) => {
    'id': id,
    'conversation': conversation,
    'kind': kind,
    'product': 'Milk',
    'category': 'Dairy',
    'excluded': excluded,
    'reviewed': 0,
    'amount': amount,
  };
  final events = [
    event('a', 'before', 'sale', amount: 999),
    event('b', 'first', 'sale', amount: 60),
    event('c', 'last', 'stockout'),
    event('d', 'last', 'sale', amount: 999, excluded: 1),
    event('e', 'after', 'sale', amount: 999),
    event('f', 'missing', 'sale', amount: 999),
  ];
  InsightsReport report(ReportTimeline timeline) => InsightsReport(
    conversations: conversations,
    observations: events,
    start: DateTime(2026, 11, 23),
    end: DateTime(2026, 11, 29),
    timeline: timeline,
  );

  test('Local inclusive dates exclude adjacent days, invalid dates and orphan events', () {
    final r = report(ReportTimeline.daily);
    expect(r.conversations.map((c) => c['id']), ['first', 'last']);
    expect(r.stats['sales'], 1);
    expect(r.stats['amount'], 60);
    expect(r.stats['stockouts'], 1);
    expect(r.stats['review'], 2);
    expect(r.products.single['sale'], 1);
    expect(r.products.single['evidence'], ['b', 'c']);
  });
  test(
    'Daily narration includes selected evidence without a sample prefix',
    () {
      final text = report(ReportTimeline.daily).summary('Shop');
      expect(text, isNot(contains('SAMPLE DATA')));
      expect(
        text,
        contains('23 November 2026: 1 conversations, 1 purchase signals'),
      );
      expect(
        text,
        contains('29 November 2026: 1 conversations, 0 purchase signals'),
      );
      expect(text, isNot(contains('999')));
    },
  );
  test('Weekly and monthly narration aggregate the same selected evidence', () {
    expect(
      report(ReportTimeline.weekly).summary('Shop'),
      isNot(contains('Weekly breakdown')),
    );
    expect(
      report(ReportTimeline.monthly).summary('Shop'),
      isNot(contains('Monthly breakdown')),
    );
  });
  test('A single-day report prints its date and totals only once', () {
    final r = InsightsReport(
      conversations: [conversations[1]],
      observations: events,
      start: DateTime(2026, 11, 23),
      end: DateTime(2026, 11, 23),
      timeline: ReportTimeline.daily,
    );
    final text = r.summary('Shop');
    expect('23 November 2026'.allMatches(text).length, 1);
    expect(text, isNot(contains('breakdown')));
    expect(text, isNot(contains('local dates')));
    expect(text, contains('INR 60 explicitly mentioned'));
    expect(text, contains('This is not total revenue'));
  });
  test('Calendar buckets cross year boundaries and handle leap years', () {
    expect(
      report(ReportTimeline.weekly).bucket(DateTime(2027, 1, 1)),
      DateTime(2026, 12, 28),
    );
    expect(
      report(ReportTimeline.monthly).bucket(DateTime(2028, 2, 29)),
      DateTime(2028, 2),
    );
  });
  test('Empty ranges do not infer a trend from all-time data', () {
    final empty = InsightsReport(
      conversations: conversations,
      observations: events,
      start: DateTime(2026, 12, 1),
      end: DateTime(2026, 12, 31),
      timeline: ReportTimeline.monthly,
    );
    expect(empty.stats['conversations'], 0);
    expect(empty.products, isEmpty);
    expect(empty.summary('Shop'), contains('No trend can be inferred'));
  });
}
