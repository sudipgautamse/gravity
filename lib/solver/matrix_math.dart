/// Pure-Dart matrix algebra engine supporting up to 5×5 matrices:
/// addition, subtraction, multiplication, scalar multiply, transpose,
/// determinant, inverse (Gauss-Jordan), trace, rank, and copy formatting.
library;

import 'dart:math' as math;

class MatrixException implements Exception {
  const MatrixException(this.message);
  final String message;

  @override
  String toString() => message;
}

class MatrixData {
  const MatrixData(this.values);
  final List<List<double>> values;

  int get rows => values.length;
  int get cols => values.isEmpty ? 0 : values[0].length;
  bool get isSquare => rows == cols && rows > 0;

  factory MatrixData.zeros(int rows, int cols) => MatrixData(
        List<List<double>>.generate(
          rows,
          (_) => List<double>.filled(cols, 0.0),
        ),
      );

  factory MatrixData.identity(int n) => MatrixData(
        List<List<double>>.generate(
          n,
          (i) => List<double>.generate(n, (j) => i == j ? 1.0 : 0.0),
        ),
      );

  MatrixData resized(int newRows, int newCols) {
    final out = MatrixData.zeros(newRows, newCols);
    final rCopy = math.min(rows, newRows);
    final cCopy = math.min(cols, newCols);
    for (var i = 0; i < rCopy; i++) {
      for (var j = 0; j < cCopy; j++) {
        out.values[i][j] = values[i][j];
      }
    }
    return out;
  }

  String formatText({int decimals = 4}) {
    final formatted = values
        .map(
          (row) => row.map((v) {
            final clean = v.abs() < 1e-10 ? 0.0 : v;
            if (clean == 0) return '0';
            if ((clean - clean.round()).abs() < 1e-9 && clean.abs() < 1e9) {
              return '${clean.round()}';
            }
            return clean
                .toStringAsFixed(decimals)
                .replaceFirst(RegExp(r'\.?0+$'), '');
          }).toList(),
        )
        .toList();

    var width = 1;
    for (final row in formatted) {
      for (final cell in row) {
        if (cell.length > width) width = cell.length;
      }
    }

    final sb = StringBuffer();
    for (var i = 0; i < formatted.length; i++) {
      sb.write('[ ');
      sb.write(formatted[i].map((c) => c.padLeft(width)).join('  '));
      sb.write(' ]');
      if (i < formatted.length - 1) sb.writeln();
    }
    return sb.toString();
  }
}

class MatrixMath {
  const MatrixMath._();

  static const int minDim = 1;
  static const int maxDim = 5;

  static MatrixData add(MatrixData a, MatrixData b) {
    if (a.rows != b.rows || a.cols != b.cols) {
      throw MatrixException(
        'Dimension mismatch: A is ${a.rows}×${a.cols}, B is ${b.rows}×${b.cols}. '
        'Addition requires matching dimensions.',
      );
    }
    return MatrixData(
      List<List<double>>.generate(
        a.rows,
        (i) => List<double>.generate(
          a.cols,
          (j) => a.values[i][j] + b.values[i][j],
        ),
      ),
    );
  }

  static MatrixData subtract(MatrixData a, MatrixData b) {
    if (a.rows != b.rows || a.cols != b.cols) {
      throw MatrixException(
        'Dimension mismatch: A is ${a.rows}×${a.cols}, B is ${b.rows}×${b.cols}. '
        'Subtraction requires matching dimensions.',
      );
    }
    return MatrixData(
      List<List<double>>.generate(
        a.rows,
        (i) => List<double>.generate(
          a.cols,
          (j) => a.values[i][j] - b.values[i][j],
        ),
      ),
    );
  }

  static MatrixData multiply(MatrixData a, MatrixData b) {
    if (a.cols != b.rows) {
      throw MatrixException(
        'Cannot multiply ${a.rows}×${a.cols} by ${b.rows}×${b.cols}. '
        'Columns of A (${a.cols}) must equal rows of B (${b.rows}).',
      );
    }
    final out = MatrixData.zeros(a.rows, b.cols);
    for (var i = 0; i < a.rows; i++) {
      for (var k = 0; k < a.cols; k++) {
        final aik = a.values[i][k];
        if (aik == 0) continue;
        for (var j = 0; j < b.cols; j++) {
          out.values[i][j] += aik * b.values[k][j];
        }
      }
    }
    return out;
  }

  static MatrixData scalarMultiply(MatrixData a, double k) {
    return MatrixData(
      List<List<double>>.generate(
        a.rows,
        (i) => List<double>.generate(a.cols, (j) => a.values[i][j] * k),
      ),
    );
  }

  static MatrixData transpose(MatrixData a) {
    return MatrixData(
      List<List<double>>.generate(
        a.cols,
        (i) => List<double>.generate(a.rows, (j) => a.values[j][i]),
      ),
    );
  }

  static double trace(MatrixData a) {
    if (!a.isSquare) {
      throw MatrixException(
        'Trace requires a square matrix (got ${a.rows}×${a.cols}).',
      );
    }
    var sum = 0.0;
    for (var i = 0; i < a.rows; i++) {
      sum += a.values[i][i];
    }
    return sum.abs() < 1e-12 ? 0.0 : sum;
  }

  static double determinant(MatrixData a) {
    if (!a.isSquare) {
      throw MatrixException(
        'Determinant requires a square matrix (got ${a.rows}×${a.cols}).',
      );
    }
    final n = a.rows;
    final m = List<List<double>>.generate(n, (i) => [...a.values[i]]);
    var sign = 1.0;
    var det = 1.0;

    for (var col = 0; col < n; col++) {
      var pivotRow = col;
      var maxVal = m[col][col].abs();
      for (var row = col + 1; row < n; row++) {
        if (m[row][col].abs() > maxVal) {
          maxVal = m[row][col].abs();
          pivotRow = row;
        }
      }
      if (maxVal < 1e-12) return 0.0;
      if (pivotRow != col) {
        final tmp = m[col];
        m[col] = m[pivotRow];
        m[pivotRow] = tmp;
        sign = -sign;
      }
      final pivot = m[col][col];
      det *= pivot;
      for (var row = col + 1; row < n; row++) {
        final f = m[row][col] / pivot;
        for (var j = col + 1; j < n; j++) {
          m[row][j] -= f * m[col][j];
        }
      }
    }
    final result = sign * det;
    return result.abs() < 1e-12 ? 0.0 : result;
  }

  static MatrixData inverse(MatrixData a) {
    if (!a.isSquare) {
      throw MatrixException(
        'Inverse requires a square matrix (got ${a.rows}×${a.cols}).',
      );
    }
    final n = a.rows;
    final aug = List<List<double>>.generate(
      n,
      (i) => [
        ...a.values[i],
        for (var j = 0; j < n; j++) i == j ? 1.0 : 0.0,
      ],
    );

    for (var col = 0; col < n; col++) {
      var pivotRow = col;
      var maxVal = aug[col][col].abs();
      for (var row = col + 1; row < n; row++) {
        if (aug[row][col].abs() > maxVal) {
          maxVal = aug[row][col].abs();
          pivotRow = row;
        }
      }
      if (maxVal < 1e-12) {
        throw const MatrixException(
          'Matrix is singular (det = 0) and has no inverse.',
        );
      }
      if (pivotRow != col) {
        final tmp = aug[col];
        aug[col] = aug[pivotRow];
        aug[pivotRow] = tmp;
      }
      final pivot = aug[col][col];
      for (var j = 0; j < 2 * n; j++) {
        aug[col][j] /= pivot;
      }
      for (var row = 0; row < n; row++) {
        if (row == col) continue;
        final f = aug[row][col];
        if (f == 0) continue;
        for (var j = 0; j < 2 * n; j++) {
          aug[row][j] -= f * aug[col][j];
        }
      }
    }

    return MatrixData(
      List<List<double>>.generate(
        n,
        (i) => List<double>.generate(n, (j) {
          final v = aug[i][n + j];
          return v.abs() < 1e-12 ? 0.0 : v;
        }),
      ),
    );
  }

  static int rank(MatrixData a) {
    final rows = a.rows;
    final cols = a.cols;
    final m = List<List<double>>.generate(rows, (i) => [...a.values[i]]);
    var r = 0;

    for (var c = 0; c < cols && r < rows; c++) {
      var pivotRow = r;
      var maxVal = m[r][c].abs();
      for (var i = r + 1; i < rows; i++) {
        if (m[i][c].abs() > maxVal) {
          maxVal = m[i][c].abs();
          pivotRow = i;
        }
      }
      if (maxVal < 1e-10) continue;
      final tmp = m[r];
      m[r] = m[pivotRow];
      m[pivotRow] = tmp;
      final pivot = m[r][c];
      for (var i = r + 1; i < rows; i++) {
        final f = m[i][c] / pivot;
        for (var j = c; j < cols; j++) {
          m[i][j] -= f * m[r][j];
        }
      }
      r++;
    }
    return r;
  }
}
