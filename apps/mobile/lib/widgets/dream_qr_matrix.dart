import 'package:material_ui/material_ui.dart';

/// Deterministic QR matrix painter derived from the VietQR payload string.
/// Renders finder patterns, timing tracks, alignment marker, and payload modules.
class DreamQrMatrix extends StatelessWidget {
  const DreamQrMatrix({
    super.key,
    required this.payload,
    this.size = 200,
    this.foregroundColor = const Color(0xFF141513),
    this.backgroundColor = Colors.white,
  });

  final String payload;
  final double size;
  final Color foregroundColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: CustomPaint(
        painter: _QrMatrixPainter(
          payload: payload,
          foregroundColor: foregroundColor,
        ),
      ),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  _QrMatrixPainter({
    required this.payload,
    required this.foregroundColor,
  });

  final String payload;
  final Color foregroundColor;

  static const int _gridSize = 25;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / _gridSize;
    final paint = Paint()
      ..color = foregroundColor
      ..style = PaintingStyle.fill;

    final matrix = _buildMatrix();
    for (var r = 0; r < _gridSize; r++) {
      for (var c = 0; c < _gridSize; c++) {
        if (matrix[r][c]) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell, r * cell, cell + 0.2, cell + 0.2),
            paint,
          );
        }
      }
    }
  }

  List<List<bool>> _buildMatrix() {
    final m = List.generate(_gridSize, (_) => List<bool>.filled(_gridSize, false));
    final reserved = List.generate(_gridSize, (_) => List<bool>.filled(_gridSize, false));

    void drawFinder(int top, int left) {
      for (var r = -1; r <= 7; r++) {
        for (var c = -1; c <= 7; c++) {
          final rr = top + r;
          final cc = left + c;
          if (rr < 0 || rr >= _gridSize || cc < 0 || cc >= _gridSize) continue;
          reserved[rr][cc] = true;
          if (r == -1 || r == 7 || c == -1 || c == 7) {
            m[rr][cc] = false;
          } else {
            final isBorder = r == 0 || r == 6 || c == 0 || c == 6;
            final isCenter = r >= 2 && r <= 4 && c >= 2 && c <= 4;
            m[rr][cc] = isBorder || isCenter;
          }
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, _gridSize - 7);
    drawFinder(_gridSize - 7, 0);

    // Alignment pattern at (16, 16)
    for (var r = -2; r <= 2; r++) {
      for (var c = -2; c <= 2; c++) {
        final rr = 18 + r;
        final cc = 18 + c;
        reserved[rr][cc] = true;
        m[rr][cc] = r.abs() == 2 || c.abs() == 2 || (r == 0 && c == 0);
      }
    }

    // Timing lines
    for (var i = 8; i < _gridSize - 8; i++) {
      reserved[6][i] = true;
      reserved[i][6] = true;
      m[6][i] = i.isEven;
      m[i][6] = i.isEven;
    }

    // Deterministic data modules seeded by payload bytes
    final bytes = payload.isEmpty ? [68, 82, 69, 65, 77] : payload.codeUnits;
    var seed = 0x9E3779B9;
    for (final b in bytes) {
      seed = ((seed * 31) ^ b) & 0x7FFFFFFF;
    }

    var bitIndex = 0;
    for (var r = 0; r < _gridSize; r++) {
      for (var c = 0; c < _gridSize; c++) {
        if (reserved[r][c]) continue;
        final byteVal = bytes[bitIndex % bytes.length];
        final hashBit = ((seed >> (bitIndex % 16)) ^ byteVal ^ (r * 7 + c * 13)) & 1;
        m[r][c] = hashBit == 1;
        bitIndex++;
      }
    }

    return m;
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter oldDelegate) {
    return oldDelegate.payload != payload || oldDelegate.foregroundColor != foregroundColor;
  }
}
