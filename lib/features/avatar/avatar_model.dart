import 'dart:ui' show Color;

/// خيارات تخصيص الشخصية. كل خيار رقم داخل قائمة ثابتة، عشان الشخصية
/// تنحفظ في Firestore كأرقام صغيرة وتنرسم بنفس الشكل عند الكل.
class Avatar {
  const Avatar({
    this.gender = Gender.boy,
    this.skin = 1,
    this.hair = 0,
    this.hairColor = 0,
    this.outfit = 0,
    this.beard = false,
  });

  /// ولد أو بنت: كل واحد له شخصيته (مرسومة لحالها) وخياراته.
  final Gender gender;
  final int skin;
  final int hair;
  final int hairColor;
  final int outfit;

  /// دقن (للولد بس).
  final bool beard;

  bool get isBoy => gender == Gender.boy;

  static const skinTones = <Color>[
    Color(0xFFF6DCC8),
    Color(0xFFEBC4A2),
    Color(0xFFD7A27B),
    Color(0xFFB77D55),
    Color(0xFF8C5738),
    Color(0xFF5F3B26),
  ];

  /// ألوان شعر طبيعية، وآخر لونين مصبوغة.
  static const hairColors = <Color>[
    Color(0xFF1C1716),
    Color(0xFF3B2619),
    Color(0xFF6A4128),
    Color(0xFF9A5A31),
    Color(0xFFC9A06A),
    Color(0xFF8B8682),
    Color(0xFF7A3A1E),
    Color(0xFF2B211C),
  ];

  static const hairStyles = HairStyle.values;

  static const outfits = <Outfit>[
    Outfit('تيشيرت', OutfitKind.tee, Color(0xFF4A6FA8)),
    Outfit('هودي', OutfitKind.hoodie, Color(0xFF5A7F64)),
    Outfit('سويتر', OutfitKind.sweater, Color(0xFF9B4A55)),
    Outfit('هودي', OutfitKind.hoodie, Color(0xFF6A5A9A)),
    Outfit('ثوب', OutfitKind.thobe, Color(0xFFF7F5EF)),
    Outfit('عباية', OutfitKind.abaya, Color(0xFF26242B)),
    Outfit('جاكيت', OutfitKind.jacket, Color(0xFF2F3E5C)),
    Outfit('تيشيرت', OutfitKind.tee, Color(0xFFC99A45)),
    // تنفتح بالمستوى
    Outfit('ثوب كحلي', OutfitKind.thobe, Color(0xFF2B3A55), level: 3),
    Outfit('هودي ذهبي', OutfitKind.hoodie, Color(0xFFC9A045), level: 5),
    Outfit('جاكيت عنابي', OutfitKind.jacket, Color(0xFF6E2633), level: 8),
    Outfit('سويتر زيتي', OutfitKind.sweater, Color(0xFF5E6B3A), level: 12),
    Outfit('عباية كحلي', OutfitKind.abaya, Color(0xFF1E2A44), level: 3),
    Outfit('ثوب رمادي', OutfitKind.thobe, Color(0xFF9A9A98)),
    Outfit('عباية بنية', OutfitKind.abaya, Color(0xFF4A3A30)),
  ];

  /// تسريحات كل جنس (بالترتيب اللي تطلع فيه بالمحرر).
  static List<HairStyle> stylesFor(Gender g) => g == Gender.boy
      ? const [HairStyle.short, HairStyle.long, HairStyle.curly, HairStyle.cap, HairStyle.ghutra, HairStyle.shemagh]
      : const [HairStyle.long, HairStyle.short, HairStyle.bun, HairStyle.curly, HairStyle.hijab];

  /// أرقام اللبس المتاح لكل جنس (الثوب للولد، والعباية للبنت).
  static List<int> outfitsFor(Gender g) => [
        for (var i = 0; i < outfits.length; i++)
          if (outfits[i].kind != (g == Gender.boy ? OutfitKind.abaya : OutfitKind.thobe)) i,
      ];

  Color get skinColor => skinTones[skin % skinTones.length];
  Color get hairColorValue => hairColors[hairColor % hairColors.length];
  /// التسريحة (لو المحفوظة مو من خيارات هالجنس، ناخذ أول وحدة).
  HairStyle get hairStyle {
    final s = hairStyles[hair % hairStyles.length];
    final ok = stylesFor(gender);
    return ok.contains(s) ? s : ok.first;
  }

  Outfit get outfitValue {
    final o = outfits[outfit % outfits.length];
    if (outfitsFor(gender).contains(outfit % outfits.length)) return o;
    // ثوب ↔ عباية بنفس اللون تقريبًا
    return isBoy ? const Outfit('ثوب', OutfitKind.thobe, Color(0xFFF7F5EF)) : const Outfit('عباية', OutfitKind.abaya, Color(0xFF26242B));
  }

  bool get hasBeard => isBoy && beard;

  /// يغيّر الجنس ويختار تسريحة ولبس مناسبين لو اللي قبل ما يناسب.
  Avatar withGender(Gender g) {
    if (g == gender) return this;
    final a = copyWith(gender: g);
    final styles = stylesFor(g);
    final hairOk = styles.contains(hairStyles[hair % hairStyles.length]);
    final outfitOk = outfitsFor(g).contains(outfit % outfits.length);
    return a.copyWith(
      hair: hairOk ? hair : styles.first.index,
      outfit: outfitOk ? outfit : outfitsFor(g).first,
      beard: g == Gender.boy ? beard : false,
    );
  }

  Avatar copyWith({Gender? gender, int? skin, int? hair, int? hairColor, int? outfit, bool? beard}) => Avatar(
        gender: gender ?? this.gender,
        skin: skin ?? this.skin,
        hair: hair ?? this.hair,
        hairColor: hairColor ?? this.hairColor,
        outfit: outfit ?? this.outfit,
        beard: beard ?? this.beard,
      );

  Map<String, dynamic> toMap() => {
        'gender': gender.index,
        'skin': skin,
        'hair': hair,
        'hairColor': hairColor,
        'outfit': outfit,
        'beard': beard,
      };

  factory Avatar.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const Avatar();
    int v(String k) => (m[k] as num?)?.toInt() ?? 0;
    final hair = v('hair');
    final g = m['gender'];
    final Gender gender;
    if (g is num) {
      gender = Gender.values[g.toInt().clamp(0, Gender.values.length - 1)];
    } else {
      // شخصيات قبل خيار الجنس: الحجاب والكعكة والعباية = بنت
      final style = hairStyles[hair % hairStyles.length];
      final kind = outfits[v('outfit') % outfits.length].kind;
      gender = style == HairStyle.hijab || style == HairStyle.bun || style == HairStyle.long || kind == OutfitKind.abaya
          ? Gender.girl
          : Gender.boy;
    }
    return Avatar(
      gender: gender,
      skin: v('skin'),
      hair: hair,
      hairColor: v('hairColor'),
      outfit: v('outfit'),
      beard: m['beard'] == true || (g == null && hairStyles[hair % hairStyles.length] == HairStyle.ghutra),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Avatar &&
      other.gender == gender &&
      other.skin == skin &&
      other.hair == hair &&
      other.hairColor == hairColor &&
      other.outfit == outfit &&
      other.beard == beard;

  @override
  int get hashCode => Object.hash(gender, skin, hair, hairColor, outfit, beard);
}

enum Gender {
  boy('ولد'),
  girl('بنت');

  const Gender(this.label);
  final String label;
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

  /// الغترة والشماغ لونهم ثابت (أبيض / أحمر وأبيض) وما ينصبغون.
  bool get isFixedCover => this == ghutra || this == shemagh;
}

enum OutfitKind { tee, hoodie, sweater, thobe, abaya, jacket }

class Outfit {
  const Outfit(this.label, this.kind, this.color, {this.level = 1});
  final String label;
  final OutfitKind kind;
  final Color color;

  /// المستوى اللي ينفتح فيه (١ = مفتوح من البداية).
  final int level;

  /// لبس طويل يغطي الرجلين.
  bool get long => kind == OutfitKind.thobe || kind == OutfitKind.abaya;
}
