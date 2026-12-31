import 'package:flutter_test/flutter_test.dart';
import 'package:structlab/solver/matrix_math.dart';

void main() {
  group('MatrixMath — Up to 5x5 Operations', () {
    test('5x5 matrix multiplication is exact', () {
      const a = MatrixData([
        [1, 2, 3, 4, 5],
        [0, 1, 2, 3, 4],
        [2, 0, 1, -1, 3],
        [1, -1, 0, 2, 1],
        [3, 2, -2, 1, 0],
      ]);
      final id = MatrixData.identity(5);
      final prod = MatrixMath.multiply(a, id);
      for (var i = 0; i < 5; i++) {
        for (var j = 0; j < 5; j++) {
          expect(prod.values[i][j], closeTo(a.values[i][j], 1e-10));
        }
      }

      final det = MatrixMath.determinant(a);
      expect(det.abs(), greaterThan(1e-3));
      final inv = MatrixMath.inverse(a);
      final checkI = MatrixMath.multiply(a, inv);
      for (var i = 0; i < 5; i++) {
        for (var j = 0; j < 5; j++) {
          expect(checkI.values[i][j], closeTo(i == j ? 1.0 : 0.0, 1e-8));
        }
      }
    });

    test('Add, subtract, transpose, scalar multiply, trace, rank', () {
      const a = MatrixData([
        [1, 2],
        [3, 4],
      ]);
      const b = MatrixData([
        [5, -1],
        [0, 2],
      ]);

      expect(MatrixMath.add(a, b).values, [
        [6, 1],
        [3, 6],
      ]);
      expect(MatrixMath.subtract(a, b).values, [
        [-4, 3],
        [3, 2],
      ]);
      expect(MatrixMath.transpose(a).values, [
        [1, 3],
        [2, 4],
      ]);
      expect(MatrixMath.scalarMultiply(a, 3).values, [
        [3, 6],
        [9, 12],
      ]);
      expect(MatrixMath.trace(a), closeTo(5, 1e-10));
      expect(MatrixMath.determinant(a), closeTo(-2, 1e-10));
      expect(MatrixMath.rank(const MatrixData([[1, 2], [2, 4]])), 1);
    });
  });
}
