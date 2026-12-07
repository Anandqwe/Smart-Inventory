import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';
import 'package:smart_inventory/services/chart_aggregator.dart';
import 'package:smart_inventory/services/filters.dart';
import 'package:smart_inventory/widgets/bargraph.dart';
import 'package:smart_inventory/widgets/revenue_graph.dart';

void main() {
  final referenceNow = DateTime(2026, 12, 7, 14, 30);

  List<Map<String, dynamic>> sampleSales() => [
    {
      'id': 1,
      'date': '2026-12-07T09:15:00',
      'total': 500.0,
      'items': jsonEncode([
        {'cost': 150.0, 'qty': 2},
      ]),
    },
    {
      'id': 2,
      'date': '2026-11-15T11:00:00',
      'total': 1200.0,
      'items': jsonEncode([
        {'cost': 400.0, 'qty': 2},
      ]),
    },
    {
      'id': 3,
      'date': '2026-06-10T16:45:00',
      'total': 850.0,
      'items': jsonEncode([
        {'cost': 500.0, 'qty': 1},
      ]),
    },
    {
      'id': 4,
      'date': '2026-01-20T10:00:00',
      'total': 2000.0,
      'items': jsonEncode([
        {'cost': 1200.0, 'qty': 1},
      ]),
    },
    {
      'id': 5,
      'date': '2025-03-05T13:20:00',
      'total': 300.0,
      'items': jsonEncode([
        {'cost': 100.0, 'qty': 1},
      ]),
    },
  ];

  group('ChartAggregator adaptive granularity & totals', () {
    test('single-day custom range uses 4-hour intervals', () {
      final result = ChartAggregator.aggregate(
        sales: sampleSales(),
        filter: GraphFilter.custom,
        customRange: DateTimeRange(
          start: DateTime(2026, 12, 7),
          end: DateTime(2026, 12, 7),
        ),
        kind: ChartKind.bar,
        includeCost: true,
        now: referenceNow,
      );

      expect(result.granularity, ChartGranularity.hourly4);
      expect(result.buckets.length, 6);
      expect(result.hasAnySale, isTrue);
      // 09:15 falls into bucket index 2 (08:00 - 12:00)
      expect(result.buckets[2].revenue, 500.0);
      expect(result.buckets[2].cost, 300.0);
    });

    test('1-month custom range stays uncongested on mobile', () {
      final range = DateTimeRange(
        start: DateTime(2026, 11, 8),
        end: DateTime(2026, 12, 7),
      );

      final lineResult = ChartAggregator.aggregate(
        sales: sampleSales(),
        filter: GraphFilter.custom,
        customRange: range,
        kind: ChartKind.line,
        now: referenceNow,
      );
      expect(lineResult.granularity, ChartGranularity.daily);
      expect(lineResult.buckets.length, 30);
      expect(
        lineResult.buckets.fold<double>(0, (s, b) => s + b.revenue),
        1700.0,
      );

      final barResult = ChartAggregator.aggregate(
        sales: sampleSales(),
        filter: GraphFilter.custom,
        customRange: range,
        kind: ChartKind.bar,
        includeCost: true,
        now: referenceNow,
      );
      expect(barResult.granularity, ChartGranularity.weekly);
      expect(barResult.buckets.length, 5);
      expect(
        barResult.buckets.fold<double>(0, (s, b) => s + b.revenue),
        1700.0,
      );
      expect(barResult.buckets.fold<double>(0, (s, b) => s + b.cost), 1100.0);
    });

    test('3-month custom range aggregates weekly for both charts', () {
      final range = DateTimeRange(
        start: DateTime(2026, 9, 8),
        end: DateTime(2026, 12, 7),
      );

      final lineResult = ChartAggregator.aggregate(
        sales: sampleSales(),
        filter: GraphFilter.custom,
        customRange: range,
        kind: ChartKind.line,
        now: referenceNow,
      );
      final barResult = ChartAggregator.aggregate(
        sales: sampleSales(),
        filter: GraphFilter.custom,
        customRange: range,
        kind: ChartKind.bar,
        includeCost: true,
        now: referenceNow,
      );

      expect(lineResult.granularity, ChartGranularity.weekly);
      expect(barResult.granularity, ChartGranularity.weekly);
      expect(barResult.buckets.length, lessThanOrEqualTo(14));
    });

    test('1-year custom range aggregates monthly for both charts', () {
      final range = DateTimeRange(
        start: DateTime(2026, 1, 1),
        end: DateTime(2026, 12, 7),
      );

      final lineResult = ChartAggregator.aggregate(
        sales: sampleSales(),
        filter: GraphFilter.custom,
        customRange: range,
        kind: ChartKind.line,
        now: referenceNow,
      );
      final barResult = ChartAggregator.aggregate(
        sales: sampleSales(),
        filter: GraphFilter.custom,
        customRange: range,
        kind: ChartKind.bar,
        includeCost: true,
        now: referenceNow,
      );

      expect(lineResult.granularity, ChartGranularity.monthly);
      expect(barResult.granularity, ChartGranularity.monthly);
      expect(lineResult.buckets.length, 12);
      expect(barResult.buckets.length, 12);
      expect(
        barResult.buckets.fold<double>(0, (s, b) => s + b.revenue),
        4550.0,
      );
      expect(barResult.buckets.fold<double>(0, (s, b) => s + b.cost), 2800.0);
    });

    test('multi-year custom range switches to quarterly/yearly', () {
      final twoYearRange = DateTimeRange(
        start: DateTime(2024, 1, 1),
        end: DateTime(2026, 12, 7),
      );
      final barQuarterly = ChartAggregator.aggregate(
        sales: sampleSales(),
        filter: GraphFilter.custom,
        customRange: twoYearRange,
        kind: ChartKind.bar,
        now: referenceNow,
      );
      expect(barQuarterly.granularity, ChartGranularity.quarterly);
      expect(barQuarterly.buckets.length, 12);

      final longRange = DateTimeRange(
        start: DateTime(2020, 1, 1),
        end: DateTime(2026, 12, 7),
      );
      final barYearly = ChartAggregator.aggregate(
        sales: sampleSales(),
        filter: GraphFilter.custom,
        customRange: longRange,
        kind: ChartKind.bar,
        now: referenceNow,
      );
      expect(barYearly.granularity, ChartGranularity.yearly);
      expect(barYearly.buckets.length, 7);
    });

    test('visibleLabelIndices never picks adjacent labels when crowded', () {
      for (int count = 6; count <= 31; count++) {
        final indices =
            ChartAggregator.visibleLabelIndices(count, maxLabels: 5).toList()
              ..sort();
        expect(indices.length, lessThanOrEqualTo(5));
        for (int i = 1; i < indices.length; i++) {
          expect(
            indices[i] - indices[i - 1],
            greaterThanOrEqualTo(2),
            reason: 'Labels collided for count=$count: $indices',
          );
        }
      }
    });
  });

  group('Graph widgets render without horizontal lines', () {
    Widget wrapMobile(Widget child) {
      return Sizer(
        builder: (context, orientation, deviceType) {
          return MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 360,
                child: SingleChildScrollView(child: child),
              ),
            ),
          );
        },
      );
    }

    testWidgets('RevenueGraph has no horizontal grid or border lines', (
      tester,
    ) async {
      await tester.pumpWidget(wrapMobile(RevenueGraph(sales: sampleSales())));
      await tester.tap(find.text('Last 7 Days'));
      await tester.pumpAndSettle();

      final lineChart = tester.widget<LineChart>(find.byType(LineChart));
      expect(lineChart.data.gridData.show, isFalse);
      expect(lineChart.data.borderData.show, isFalse);
    });

    testWidgets('ProfitBarChart has no horizontal grid or border lines', (
      tester,
    ) async {
      await tester.pumpWidget(wrapMobile(ProfitBarChart(sales: sampleSales())));
      await tester.pumpAndSettle();

      final barChart = tester.widget<BarChart>(find.byType(BarChart));
      expect(barChart.data.gridData.show, isFalse);
      expect(barChart.data.borderData.show, isFalse);
    });
  });
}
