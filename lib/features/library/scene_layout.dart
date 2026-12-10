/// أبعاد مشهد المكتبة بإحداثيات افتراضية (360×560) تتكبر حسب الشاشة.
class SceneLayout {
  static const width = 360.0;
  static const height = 560.0;
  static const wallHeight = 180.0;

  static const px = 4.0; // حجم بكسل الشخصية
  static const rows = 2;
  static const seatsPerRow = 6;
  static const seatCount = rows * seatsPerRow;

  static const tableLeft = 10.0;
  static const tableRight = 330.0;
  static const tableHeight = 64.0;
  static const firstTableTop = 300.0;
  static const rowGap = 170.0;

  /// الشخصية تقوم 3 بكسلات (12 نقطة) لما توقف.
  static const standLift = 12.0;

  /// نقطة الدخول والخروج (يمين المشهد، برا الشاشة).
  static const entryX = width + 30;

  static int rowOf(int seatIndex) => (seatIndex ~/ seatsPerRow) % rows;

  static double tableTop(int row) => firstTableTop + row * rowGap;

  static double seatX(int seatIndex) => 40.0 + (seatIndex % seatsPerRow) * 50.0;

  /// أعلى الشخصية وهي جالسة: الصفوف 0-11 فوق الطاولة، والباقي مخفي وراها.
  static double sitTop(int seatIndex) => tableTop(rowOf(seatIndex)) - 12 * px;
}
