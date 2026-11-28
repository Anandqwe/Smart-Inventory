import 'dart:convert';

class _JsonParse {
  static int toInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) {
      return value.isFinite ? value.round() : fallback;
    }
    if (value is String) {
      final parsedInt = int.tryParse(value.trim());
      if (parsedInt != null) return parsedInt;
      final parsedDouble = double.tryParse(value.trim());
      if (parsedDouble != null && parsedDouble.isFinite) {
        return parsedDouble.round();
      }
    }
    return fallback;
  }

  static double toDouble(dynamic value, {double fallback = 0.0}) {
    if (value is num) {
      final result = value.toDouble();
      return result.isFinite ? result : fallback;
    }
    if (value is String) {
      final parsed = double.tryParse(value.trim());
      if (parsed != null && parsed.isFinite) return parsed;
    }
    return fallback;
  }

  static bool toBool(dynamic value, {bool fallback = false}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true' || normalized == '1') return true;
      if (normalized == 'false' || normalized == '0') return false;
    }
    return fallback;
  }

  static String toStringValue(dynamic value, {String fallback = ''}) {
    if (value == null) return fallback;
    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  static List<String> toStringList(dynamic value) {
    if (value is! List) return const [];
    return List<String>.unmodifiable(
      value
          .where((item) => item != null)
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty),
    );
  }
}

class SmartRestockResponse {
  final List<InventoryPrediction> predictions;
  final List<AssociationRule> associationRules;

  const SmartRestockResponse({
    required this.predictions,
    required this.associationRules,
  });

  factory SmartRestockResponse.fromJson(Map<String, dynamic> json) {
    final dynamic rawPredictions = json['predictions'];
    final dynamic rawRules = json['association_rules'];

    final List<InventoryPrediction> predictions = rawPredictions is List
        ? List<InventoryPrediction>.unmodifiable(
            rawPredictions.whereType().map(
              (item) =>
                  InventoryPrediction.fromJson(Map<String, dynamic>.from(item)),
            ),
          )
        : const [];

    final List<AssociationRule> rules = rawRules is List
        ? List<AssociationRule>.unmodifiable(
            rawRules.whereType().map(
              (item) =>
                  AssociationRule.fromJson(Map<String, dynamic>.from(item)),
            ),
          )
        : const [];

    return SmartRestockResponse(
      predictions: predictions,
      associationRules: rules,
    );
  }

  /// Safe entry point for decoding raw response strings (compatible with `compute()`).
  static SmartRestockResponse parseFromJsonString(String rawJson) {
    final dynamic decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const FormatException(
        'Expected a JSON object for SmartRestockResponse.',
      );
    }
    return SmartRestockResponse.fromJson(Map<String, dynamic>.from(decoded));
  }
}

class InventoryPrediction {
  final int productId;
  final String productName;
  final int currentStock;
  final double dailyVelocity;
  final int daysRemaining;
  final int reorderPoint;
  final bool needsReorder;
  final int recommendedOrderQty;
  final String status;

  const InventoryPrediction({
    required this.productId,
    required this.productName,
    required this.currentStock,
    required this.dailyVelocity,
    required this.daysRemaining,
    required this.reorderPoint,
    required this.needsReorder,
    required this.recommendedOrderQty,
    required this.status,
  });

  factory InventoryPrediction.fromJson(Map<String, dynamic> json) {
    return InventoryPrediction(
      productId: _JsonParse.toInt(json['product_id']),
      productName: _JsonParse.toStringValue(json['product_name']),
      currentStock: _JsonParse.toInt(json['current_stock']),
      dailyVelocity: _JsonParse.toDouble(json['daily_velocity']),
      daysRemaining: _JsonParse.toInt(json['days_remaining'], fallback: 999),
      reorderPoint: _JsonParse.toInt(json['reorder_point']),
      needsReorder: _JsonParse.toBool(json['needs_reorder']),
      recommendedOrderQty: _JsonParse.toInt(json['recommended_order_qty']),
      status: _JsonParse.toStringValue(json['status'], fallback: 'Optimal'),
    );
  }
}

class AssociationRule {
  final List<String> antecedents;
  final List<String> consequents;
  final double support;
  final double confidence;
  final double lift;

  const AssociationRule({
    required this.antecedents,
    required this.consequents,
    required this.support,
    required this.confidence,
    required this.lift,
  });

  factory AssociationRule.fromJson(Map<String, dynamic> json) {
    return AssociationRule(
      antecedents: _JsonParse.toStringList(json['antecedents']),
      consequents: _JsonParse.toStringList(json['consequents']),
      support: _JsonParse.toDouble(json['support']),
      confidence: _JsonParse.toDouble(json['confidence']),
      lift: _JsonParse.toDouble(json['lift']),
    );
  }
}