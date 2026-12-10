import 'dart:ui';

/// أبعاد مشهد المكتبة بإحداثيات افتراضية (390×660) تتكبر حسب الشاشة.
/// صفين طاولات: الخلفي أصغر شوي (عمق ومنظور)، والأمامي أكبر.
class SceneLayout {
  static const width = 390.0;
  static const height = 660.0;
  static const wallHeight = 318.0;

  static const rows = 2;
  static const seatsPerRow = 6;
  static const seatCount = rows * seatsPerRow;

  /// نقطة الدخول والخروج (يمين المشهد، برا الشاشة).
  static const entryX = width + 50;

  static int rowOf(int seatIndex) => (seatIndex ~/ seatsPerRow) % rows;

  static double scaleOf(int row) => row == 0 ? 0.84 : 1.0;

  /// عرض الشخصية بالصف.
  static double charWidth(int row) => 68 * scaleOf(row);
  static double charHeight(int row) => charWidth(row) * 1.5;

  static double tableTop(int row) => row == 0 ? 434.0 : 604.0;
  static double tableLeft(int row) => row == 0 ? 40.0 : 8.0;
  static double tableRight(int row) => width - tableLeft(row);
  static double tableThickness(int row) => 30 * scaleOf(row);

  static double seatX(int seatIndex) {
    final row = rowOf(seatIndex);
    final i = seatIndex % seatsPerRow;
    final l = tableLeft(row) + 38 * scaleOf(row);
    final r = tableRight(row) - 38 * scaleOf(row);
    return l + (r - l) * i / (seatsPerRow - 1);
  }

  /// أعلى الشخصية وهي جالسة: الطاولة تغطي من تحت الكتاب.
  static double sitTop(int seatIndex) {
    final row = rowOf(seatIndex);
    return tableTop(row) - charHeight(row) * (114 / 150);
  }

  /// كم ترتفع لما توقف.
  static double standLift(int row) => charHeight(row) * 0.13;

  static Offset tagAnchor(int seatIndex, double top) =>
      Offset(seatX(seatIndex), top - 6 * scaleOf(rowOf(seatIndex)));
}
