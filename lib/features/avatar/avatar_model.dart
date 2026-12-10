import 'dart:ui' show Color;

/// خيارات تخصيص الشخصية. كل خيار رقم داخل قائمة ثابتة، عشان الشخصية
/// تنحفظ في Firestore كأرقام صغيرة وتنرسم بنفس الشكل عند الكل.
class Avatar {
  const Avatar({
    this.skin = 1,
    this.hair = 0,
    this.hairColor = 0,
    this.outfit = 0,
  });

  final int skin;
  final int hair;
  final int hairColor;
  final int outfit;

  static const skinTones = <Color>[
    Color(0xFFFFE3CF),
    Color(0xFFF6CDA8),
    Color(0xFFE3AD82),
    Color(0xFFC68B5E),
    Color(0xFF9A6440),
    Color(0xFF6B4129),
  ];

  static const hairColors = <Color>[
    Color(0xFF2A2321),
    Color(0xFF5B3A26),
    Color(0xFF9A5B2E),
    Color(0xFFD9A35B),
    Color(0xFF8E3B3B),
    Color(0xFF3D4C7A),
    Color(0xFF5E7A5A),
    Color(0xFFB7A9C9),
  ];

  static const hairStyles = HairStyle.values;

  static const outfits = <Outfit>[
    Outfit('تيشيرت', OutfitKind.tee, Color(0xFF4F7FD9)),
    Outfit('هودي', OutfitKind.hoodie, Color(0xFF5E8F6E)),
    Outfit('سويتر', OutfitKind.sweater, Color(0xFF9B4A55)),
    Outfit('هودي', OutfitKind.hoodie, Color(0xFF7B63C7)),
    Outfit('ثوب', OutfitKind.thobe, Color(0xFFF7F5EF)),
    Outfit('عباية', OutfitKind.abaya, Color(0xFF26242B)),
    Outfit('جاكيت', OutfitKind.jacket, Color(0xFF2F3E5C)),
    Outfit('تيشيرت', OutfitKind.tee, Color(0xFFE0A93E)),
  ];

  Color get skinColor => skinTones[skin % skinTones.length];
  Color get hairColorValue => hairColors[hairColor % hairColors.length];
  HairStyle get hairStyle => hairStyles[hair % hairStyles.length];
  Outfit get outfitValue => outfits[outfit % outfits.length];

  Avatar copyWith({int? skin, int? hair, int? hairColor, int? outfit}) => Avatar(
        skin: skin ?? this.skin,
        hair: hair ?? this.hair,
        hairColor: hairColor ?? this.hairColor,
        outfit: outfit ?? this.outfit,
      );

  Map<String, dynamic> toMap() =>
      {'skin': skin, 'hair': hair, 'hairColor': hairColor, 'outfit': outfit};

  factory Avatar.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const Avatar();
    int v(String k) => (m[k] as num?)?.toInt() ?? 0;
    return Avatar(
        skin: v('skin'), hair: v('hair'), hairColor: v('hairColor'), outfit: v('outfit'));
  }

  @override
  bool operator ==(Object other) =>
      other is Avatar &&
      other.skin == skin &&
      other.hair == hair &&
      other.hairColor == hairColor &&
      other.outfit == outfit;

  @override
  int get hashCode => Object.hash(skin, hair, hairColor, outfit);
}

enum HairStyle {
  short('قصير'),
  long('طويل'),
  curly('كيرلي'),
  bun('كعكة'),
  cap('كاب'),
  hijab('حجاب'),
  ghutra('غترة'),
  shemagh('شماغ');

  const HairStyle(this.label);
  final String label;

  /// أغطية الرأس تستخدم "اللون" كلون القماش بدل لون الشعر.
  bool get isCovering => this == hijab || this == ghutra || this == shemagh;
}

enum OutfitKind { tee, hoodie, sweater, thobe, abaya, jacket }

class Outfit {
  const Outfit(this.label, this.kind, this.color);
  final String label;
  final OutfitKind kind;
  final Color color;

  /// لبس طويل يغطي الرجلين.
  bool get long => kind == OutfitKind.thobe || kind == OutfitKind.abaya;
}
