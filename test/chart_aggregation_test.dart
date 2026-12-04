import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/services/filters.dart';
import 'package:smart_inventory/widgets/bargraph.dart';
import 'package:smart_inventory/widgets/chart_helpers.dart';
import 'package:smart_inventory/widgets/revenue_graph.dart';

void main() {
  group('ChartMetricsHelper.aggregateSales', () {
    final sampleSales = <Map<String, dynamic>>[
      {
        'id': 1,
        'date': '2025-12-10T10:00:00.000',
        'total': 500.0,
        'items': jsonEncode([
          {'cost': 100.0, 'qty': 3},
        ]),
      },
      {
        'id': 2,
        'date': '2026-01-15T14:30:00.000',
        'total': 1200.0,
        'items': jsonEncode([
          {'cost': 400.0, 'qty': 2},
        ]),
      },
      {
        'id': 3,
        'date': '2026-11-10T09:15:00.000',
        'total': 800.0,
        'items': jsonEncode([
          {'cost': 250.0, 'qty': 2},
        ]),
      },
      {
        'id': 4,
        'date': '2026-12-03T17:45:00.000',
        'total': 1500.0,
        'items': jsonEncode([
          {'cost': 500.0, 'qty': 2},
        ]),
      },
    ];

    test('aggregates single custom day into 6 intraday 4-hour buckets', () {
      final result = ChartMetricsHelper.aggregateSales(
        sales: sampleSales,
        filter: GraphFilter.custom,
        customRange: DateTimeRange(
          start: DateTime(2026, 12, 3),
          end: DateTime(2026, 12, 3),
        ),
        includeCost: true,
      );

      expect(result.buckets.length, 6);
      expect(result.granularityLabel, '4-hour view');
      expect(result.hasAnySale, isTrue);
      // 17:45 falls in 16:00-20:00 (index 4)
      expect(result.buckets[4].revenue, 1500.0);
      expect(result.buckets[4].cost, 1000.0);
    });

    test('aggregates 1-month custom range into compact multi-day buckets', () {
      final result = ChartMetricsHelper.aggregateSales(
        sales: sampleSales,
        filter: GraphFilter.custom,
        customRange: DateTimeRange(
          start: DateTime(2026, 11, 4),
          end: DateTime(2026, 12, 4),
        ),
        includeCost: true,
      );

      expect(result.buckets.length, inInclusiveRange(5, 7));
      expect(result.hasAnySale, isTrue);
      final totalRev = result.buckets.fold<double>(
        0.0,
        (sum, b) => sum + b.revenue,
      );
      expect(totalRev, 2300.0);
    });

    test('aggregates 1-year custom range into monthly buckets without cross-year collisions', () {
      final result = ChartMetricsHelper.aggregateSales(
        sales: sampleSales,
        filter: GraphFilter.custom,
        customRange: DateTimeRange(
          start: DateTime(2025, 12, 4),
          end: DateTime(2026, 12, 4),
        ),
        includeCost: true,
      );

      // Dec 2025 through Dec 2026 = 13 monthly buckets
      expect(result.buckets.length, 13);
      expect(result.granularityLabel, 'Monthly view');
      expect(result.hasAnySale, isTrue);
      // Dec 2025 is bucket 0, Dec 2026 is bucket 12 — kept strictly separate!
      expect(result.buckets.first.revenue, 500.0);
      expect(result.buckets.last.revenue, 1500.0);
      expect(result.buckets.first.axisLabel, isNot(result.buckets.last.axisLabel));
    });

    test('aggregates multi-year range into quarterly or yearly buckets', () {
      final quarterly = ChartMetricsHelper.aggregateSales(
        sales: sampleSales,
        filter: GraphFilter.custom,
        customRange: DateTimeRange(
          start: DateTime(2024, 1, 1),
          end: DateTime(2026, 12, 4),
        ),
      );
      expect(quarterly.granularityLabel, 'Quarterly view');
      expect(quarterly.buckets.length, 12);

      final yearly = ChartMetricsHelper.aggregateSales(
        sales: sampleSales,
        filter: GraphFilter.custom,
        customRange: DateTimeRange(
          start: DateTime(2020, 1, 1),
          end: DateTime(2026, 12, 4),
        ),
      );
      expect(yearly.granularityLabel, 'Yearly view');
      expect(yearly.buckets.length, 7);
    });

    test('computeVisibleLabelIndices prevents label overlap on narrow mobile screens', () {
      final visible = ChartMetricsHelper.computeVisibleLabelIndices(
        13,
        280.0,
        minLabelWidth: 50.0,
      );
      expect(visible.length, lessThanOrEqualTo(5));
      expect(visible.contains(0), isTrue);
      expect(visible.contains(12), isTrue);
    });
  });

  group('Mobile chart rendering', () {
    testWidgets('RevenueGraph and ProfitBarChart render cleanly on 360px mobile width', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final sales = [
        {
          'id': 1,
          'date': DateTime.now().toIso8601String(),
          'total': 750.0,
          'items': jsonEncode([
            {'cost': 200.0, 'qty': 2},
          ]),
        },
      ];

      await tester.pumpWidget(
        Sizer(
          builder: (context, orientation, deviceType) {
            return MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      RevenueGraph(sales: sales),
                      ProfitBarChart(sales: sales),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byType(RevenueGraph), findsOneWidget);
      expect(find.byType(ProfitBarChart), findsOneWidget);
      expect(find.text('Custom'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });
  });
}
