import 'package:flutter_test/flutter_test.dart';
import 'package:structlab/solver/land_area_converter.dart';

void main() {
  group('LandAreaConverter — Exact Official Nepal & Global Units', () {
    test('Ropani-Aana-Paisa-Dam exact ratios', () {
      const r1 = LandAreaUnit.ropani;
      expect(r1.toSqMeters, closeTo(508.73704704, 1e-6));
      expect(LandAreaUnit.sqFoot.fromSqMeters(r1.toSqMeters), closeTo(5476.0, 1e-6));
      expect(LandAreaUnit.aana.fromSqMeters(r1.toSqMeters), closeTo(16.0, 1e-8));
      expect(LandAreaUnit.paisa.fromSqMeters(r1.toSqMeters), closeTo(64.0, 1e-8));
      expect(LandAreaUnit.dam.fromSqMeters(r1.toSqMeters), closeTo(256.0, 1e-8));

      final sqM = LandAreaConverter.fromRapd(ropani: 2, aana: 5, paisa: 3, dam: 2);
      final back = LandAreaConverter.toRapd(sqM);
      expect(back.ropani, 2);
      expect(back.aana, 5);
      expect(back.paisa, 3);
      expect(back.dam, closeTo(2.0, 1e-6));
    });

    test('Bigha-Kattha-Dhur exact ratios', () {
      const b1 = LandAreaUnit.bigha;
      expect(b1.toSqMeters, closeTo(6772.631616, 1e-6));
      expect(LandAreaUnit.sqFoot.fromSqMeters(b1.toSqMeters), closeTo(72900.0, 1e-6));
      expect(LandAreaUnit.kattha.fromSqMeters(b1.toSqMeters), closeTo(20.0, 1e-8));
      expect(LandAreaUnit.dhur.fromSqMeters(b1.toSqMeters), closeTo(400.0, 1e-8));

      final sqM = LandAreaConverter.fromBkd(bigha: 1, kattha: 12, dhur: 7.5);
      final back = LandAreaConverter.toBkd(sqM);
      expect(back.bigha, 1);
      expect(back.kattha, 12);
      expect(back.dhur, closeTo(7.5, 1e-6));
    });

    test('Cross-system Hectare, Acre, Yard, Inch, Meter conversions', () {
      expect(LandAreaUnit.sqMeter.fromSqMeters(10000), closeTo(10000, 1e-8));
      expect(LandAreaUnit.hectare.fromSqMeters(10000), closeTo(1.0, 1e-8));
      expect(LandAreaUnit.ropani.fromSqMeters(10000), closeTo(19.656519, 1e-4));
      expect(LandAreaUnit.bigha.fromSqMeters(10000), closeTo(1.476531, 1e-4));
      expect(LandAreaUnit.sqYard.fromSqMeters(LandAreaUnit.acre.toSqMeters), closeTo(4840.0, 1e-5));
      expect(LandAreaUnit.sqInch.fromSqMeters(LandAreaUnit.sqFoot.toSqMeters), closeTo(144.0, 1e-6));
    });
  });
}
