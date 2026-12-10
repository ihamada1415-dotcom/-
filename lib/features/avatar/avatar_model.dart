import 'dart:ui' show Color;

/// خيارات تخصيص الشخصية. كل خيار عبارة عن رقم (index) داخل قائمة ثابتة،
/// عشان الشخصية تنحفظ في Firestore كأرقام صغيرة وتنرسم بنفس الشكل عند الكل.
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
    Color(0xFFFFE0C4),
    Color(0xFFF1C28E),
    Color(0xFFD59A6A),
    Color(0xFFA8693F),
    Color(0xFF6E4226),
  ];

  static const hairColors = <Color>[
    Color(0xFF1E1A18),
    Color(0xFF5A3A22),
    Color(0xFFB0702C),
    Color(0xFFE2C27A),
    Color(0xFF9A2E2E),
    Color(0xFF3B4F8C),
  ];

  static const hairStyles = <HairStyle>[
    HairStyle.short,
    HairStyle.long,
    HairStyle.spiky,
    HairStyle.bun,
    HairStyle.cap,
    HairStyle.hijab,
    HairStyle.ghutra,
  ];

  static const outfits = <Outfit>[
    Outfit('تيشيرت أزرق', Color(0xFF3D6FD9), Color(0xFF2B50A3), Color(0xFF2E2E3A)),
    Outfit('هودي أخضر', Color(0xFF3FA36B), Color(0xFF2C7A4F), Color(0xFF3A3328),
        hoodie: true),
    Outfit('تيشيرت أحمر', Color(0xFFD9483D), Color(0xFFA3322B), Color(0xFF2E2E3A)),
    Outfit('هودي بنفسجي', Color(0xFF8A5CD6), Color(0xFF6440A3), Color(0xFF26262E),
        hoodie: true),
    Outfit('ثوب', Color(0xFFF4F4F0), Color(0xFFD6D6CE), Color(0xFFF4F4F0),
        long: true),
    Outfit('عباية', Color(0xFF1F1F24), Color(0xFF111114), Color(0xFF1F1F24),
        long: true),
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
  spiky('منكوش'),
  bun('كعكة'),
  cap('كاب'),
  hijab('حجاب'),
  ghutra('غترة');

  const HairStyle(this.label);
  final String label;
}

class Outfit {
  const Outfit(this.label, this.main, this.dark, this.pants,
      {this.hoodie = false, this.long = false});
  final String label;
  final Color main;
  final Color dark;
  final Color pants;
  final bool hoodie;

  /// لبس طويل (ثوب / عباية) يغطي الرجلين.
  final bool long;
}
