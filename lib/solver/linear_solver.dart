/// Dense linear system solver using Gaussian elimination with partial pivoting.
/// Includes diagonal scaling tolerance checks to catch unstable mechanisms.
library;

class SingularMatrixException implements Exception {
  const SingularMatrixException(this.message);
  final String message;

  @override
  String toString() => message;
}

class LinearSolver {
  const LinearSolver._();

  /// Solves `A * x = b` without mutating `a` or `b`.
  /// Throws [SingularMatrixException] if the system is singular or ill-conditioned.
  static List<double> solve(List<List<double>> a, List<double> b) {
    final n = b.length;
    if (n == 0) return const [];

    // Copy into augmented matrix [A | b].
    final m = List<List<double>>.generate(
      n,
      (i) => [...a[i], b[i]],
    );

    // Estimate overall matrix norm for relative pivot tolerance.
    var maxEntry = 0.0;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final v = m[i][j].abs();
        if (v > maxEntry) maxEntry = v;
      }
    }
    if (maxEntry < 1e-18) {
      throw const SingularMatrixException(
        'Structure has zero stiffness. Add members and supports.',
      );
    }

    final pivotTol = maxEntry * 1e-11;

    // Forward elimination with partial pivoting.
    for (var col = 0; col < n; col++) {
      var pivotRow = col;
      var maxVal = m[col][col].abs();
      for (var row = col + 1; row < n; row++) {
        final v = m[row][col].abs();
        if (v > maxVal) {
          maxVal = v;
          pivotRow = row;
        }
      }

      if (maxVal < pivotTol) {
        throw const SingularMatrixException(
          'Structure is statically unstable (mechanism detected). '
          'Check support restraints, member connectivity, or add bracing.',
        );
      }

      if (pivotRow != col) {
        final tmp = m[col];
        m[col] = m[pivotRow];
        m[pivotRow] = tmp;
      }

      final pivot = m[col][col];
      for (var row = col + 1; row < n; row++) {
        final factor = m[row][col] / pivot;
        if (factor == 0.0) continue;
        m[row][col] = 0.0;
        for (var j = col + 1; j <= n; j++) {
          m[row][j] -= factor * m[col][j];
        }
      }
    }

    // Back substitution.
    final x = List<double>.filled(n, 0.0);
    for (var i = n - 1; i >= 0; i--) {
      var sum = m[i][n];
      for (var j = i + 1; j < n; j++) {
        sum -= m[i][j] * x[j];
      }
      x[i] = sum / m[i][i];
      if (!x[i].isFinite) {
        throw const SingularMatrixException(
          'Numerical instability detected while solving displacements. '
          'Check stiffness values (E, A, I) and support conditions.',
        );
      }
    }

    return x;
  }

  /// Matrix-vector multiplication `A * v`.
  static List<double> matVec(List<List<double>> a, List<double> v) {
    final rows = a.length;
    final cols = v.length;
    final out = List<double>.filled(rows, 0.0);
    for (var i = 0; i < rows; i++) {
      var s = 0.0;
      for (var j = 0; j < cols; j++) {
        s += a[i][j] * v[j];
      }
      out[i] = s;
    }
    return out;
  }

  /// Matrix-matrix multiplication `A * B`.
  static List<List<double>> matMul(List<List<double>> a, List<List<double>> b) {
    final rows = a.length;
    final inner = b.length;
    final cols = b[0].length;
    final out = List<List<double>>.generate(
      rows,
      (_) => List<double>.filled(cols, 0.0),
    );
    for (var i = 0; i < rows; i++) {
      for (var k = 0; k < inner; k++) {
        final aik = a[i][k];
        if (aik == 0.0) continue;
        for (var j = 0; j < cols; j++) {
          out[i][j] += aik * b[k][j];
        }
      }
    }
    return out;
  }

  /// Matrix transpose `A^T`.
  static List<List<double>> transpose(List<List<double>> a) {
    final rows = a.length;
    final cols = a[0].length;
    final out = List<List<double>>.generate(
      cols,
      (_) => List<double>.filled(rows, 0.0),
    );
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < cols; j++) {
        out[j][i] = a[i][j];
      }
    }
    return out;
  }
}
