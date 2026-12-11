import 'package:flutter_test/flutter_test.dart';
import 'package:library_focus/features/avatar/avatar_model.dart';

void main() {
  test('الجنس والدقن ينحفظون ويرجعون', () {
    const a = Avatar(gender: Gender.girl, skin: 2, hair: 3, hairColor: 1, outfit: 5);
    expect(Avatar.fromMap(a.toMap()), a);
    const b = Avatar(gender: Gender.boy, hair: 0, beard: true);
    expect(Avatar.fromMap(b.toMap()).hasBeard, isTrue);
  });

  test('الشخصيات القديمة (قبل خيار الجنس) يتعرف جنسها', () {
    expect(Avatar.fromMap({'hair': HairStyle.hijab.index, 'outfit': 5}).gender, Gender.girl);
    final ghutra = Avatar.fromMap({'hair': HairStyle.ghutra.index, 'outfit': 4});
    expect(ghutra.gender, Gender.boy);
    expect(ghutra.hasBeard, isTrue, reason: 'الغترة كانت تجي بدقن');
  });

  test('كل جنس يشوف تسريحاته ولبسه بس', () {
    for (final g in Gender.values) {
      for (var h = 0; h < Avatar.hairStyles.length; h++) {
        for (var o = 0; o < Avatar.outfits.length; o++) {
          final a = Avatar(gender: g, hair: h, outfit: o);
          expect(Avatar.stylesFor(g), contains(a.hairStyle));
          expect(a.outfitValue.kind, isNot(g == Gender.boy ? OutfitKind.abaya : OutfitKind.thobe));
        }
      }
    }
  });

  test('الشماغ للولد، غطاء لونه ثابت، وينحفظ', () {
    expect(Avatar.stylesFor(Gender.boy), contains(HairStyle.shemagh));
    expect(Avatar.stylesFor(Gender.girl), isNot(contains(HairStyle.shemagh)));
    expect(HairStyle.shemagh.isCovering, isTrue);
    expect(HairStyle.shemagh.isFixedCover, isTrue);
    expect(HairStyle.hijab.isFixedCover, isFalse);
    final a = Avatar(gender: Gender.boy, hair: HairStyle.shemagh.index, beard: true);
    expect(Avatar.fromMap(a.toMap()).hairStyle, HairStyle.shemagh);
  });

  test('تغيير الجنس يختار شي مناسب ويشيل الدقن عن البنت', () {
    final boy = Avatar(gender: Gender.boy, hair: HairStyle.ghutra.index, outfit: 4, beard: true);
    final girl = boy.withGender(Gender.girl);
    expect(girl.hasBeard, isFalse);
    expect(Avatar.stylesFor(Gender.girl), contains(Avatar.hairStyles[girl.hair]));
    expect(Avatar.outfitsFor(Gender.girl), contains(girl.outfit));
  });
}
