import 'package:flutter_test/flutter_test.dart';
import 'package:smart_inventory/validator.dart';

void main() {
  group('AppValidators.validateProductName', () {
    test('rejects null or empty/whitespace product names', () {
      expect(AppValidators.validateProductName(null), isNotNull);
      expect(AppValidators.validateProductName(''), isNotNull);
      expect(AppValidators.validateProductName('   '), isNotNull);
    });

    test('rejects product names starting with a numeric character', () {
      expect(AppValidators.validateProductName('1kg Sugar'), isNotNull);
      expect(AppValidators.validateProductName('0Milk'), isNotNull);
      expect(AppValidators.validateProductName('  99Store Item'), isNotNull);
    });

    test('allows product names starting with a letter and digits later', () {
      expect(AppValidators.validateProductName('Sugar 1kg'), isNull);
      expect(AppValidators.validateProductName('A1 Milk'), isNull);
    });
  });
}
