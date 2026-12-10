import 'dart:ui';

/// أبعاد مشهد المكتبة بإحداثيات افتراضية (390×660) تتكبر حسب الشاشة.
/// صفين طاولات: الخلفي أصغر شوي (عمق ومنظور)، والأمامي أكبر.
///
/// المشهد مرسوم ثلاثي الأبعاد في Blender (tools/blender/library_scene.py)،
/// والأرقام هنا مطابقة لإسقاط الكاميرا هناك (assets/library/layout.json).
class SceneLayout {
  static const width = 390.0;
  static const height = 660.0;

  /// خط التقاء الأرضية بالجدار.
  static const wallHeight = 450.0;

  static const rows = 2;
  static const seatsPerRow = 6;
  static const seatCount = rows * seatsPerRow;

  /// نقطة الدخول والخروج (يمين المشهد، برا الشاشة).
  static const entryX = width + 50;

  static int rowOf(int seatIndex) => (seatIndex ~/ seatsPerRow) % rows;

  static double scaleOf(int row) => row == 0 ? 0.84 : 1.0;

  /// عرض الشخصية بالصف.
  static double charWidth(int row) => 92 * scaleOf(row);
  static double charHeight(int row) => charWidth(row) * 1.5;

  static double tableTop(int row) => row == 0 ? 434.0 : 604.0;
  static double tableLeft(int row) => row == 0 ? 34.34 : 3.74;
  static double tableRight(int row) => width - tableLeft(row);

  static const _seatXs = [
    [69.83, 119.9, 169.97, 220.03, 270.1, 320.17],
    [45.99, 105.59, 165.2, 224.8, 284.41, 344.01],
  ];

  static double seatX(int seatIndex) => _seatXs[rowOf(seatIndex)][seatIndex % seatsPerRow];

  /// أعلى الشخصية وهي جالسة: طرف الطاولة البعيد يقطعها عند الخصر
  /// (السطر 104 من 150 في رسام الشخصية).
  static double sitTop(int seatIndex) {
    final row = rowOf(seatIndex);
    return tableTop(row) - charHeight(row) * (104 / 150);
  }

  /// وين يقطع طرف الطاولة شخصية أعلاها [top]، بوحدات رسام الشخصية.
  static double clipLineFor(int row, double top) => (tableTop(row) - top) / charHeight(row) * 150;

  /// لمبات المكتب (بين كل كرسيين) ومستوى ضوها.
  static List<double> lampXs(int row) => row == 0 ? const [93.8, 195.0, 296.2] : const [74.28, 195.0, 315.72];
  static double lampY(int row) => row == 0 ? 413.9 : 582.0;

  /// اللمبات المعلقة.
  static const pendants = [Offset(66.0, 155.1), Offset(324.0, 155.1)];

  /// كم ترتفع لما توقف.
  static double standLift(int row) => charHeight(row) * 0.13;

  static Offset tagAnchor(int seatIndex, double top) =>
      Offset(seatX(seatIndex), top - 6 * scaleOf(rowOf(seatIndex)));
}
