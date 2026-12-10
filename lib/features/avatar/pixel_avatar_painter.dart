import 'package:material_ui/material_ui.dart';

import 'avatar_model.dart';

enum AvatarPose { standing, walkA, walkB, sittingReading, cheering }

/// يرسم الشخصية كبكسلات على شبكة 12×17.
/// الطبقات: الجسم (بشرة/عيون/لبس/بنطلون/حذاء) ← الشعر أو غطاء الرأس ← الكتاب.
class PixelAvatarPainter extends CustomPainter {
  PixelAvatarPainter({required this.avatar, this.pose = AvatarPose.standing, this.pageFlip = false});

  final Avatar avatar;
  final AvatarPose pose;

  /// لما يقرأ: يقلب الصفحة (تغيير بسيط في لون الكتاب).
  final bool pageFlip;

  static const gridW = 12;
  static const gridH = 17;

  // البشرة S، العيون E، اللبس O، اللبس الغامق D، البنطلون P، الحذاء B
  static const _head = [
    '............',
    '............',
    '...SSSSSS...',
    '...SSSSSS...',
    '...SESSES...',
    '...SSSSSS...',
    '....SSSS....',
  ];
  static const _torso = [
    '..OOOOOOOO..',
    '.OOOOOOOOOO.',
    '.SOOOOOOOOS.',
    '.SOOOOOOOOS.',
    '..OOOOOOOO..',
  ];
  static const _torsoHoodie = [
    '..DOOOOOOD..',
    '.OOODDDDOOO.',
    '.SOOOOOOOOS.',
    '.SODDDDDDOS.',
    '..OOOOOOOO..',
  ];
  static const _torsoCheer = [
    'S.OOOOOOOO.S',
    'SOOOOOOOOOOS',
    '.OOOOOOOOOO.',
    '.OOOOOOOOOO.',
    '..OOOOOOOO..',
  ];
  static const _legsStand = [
    '..PPPPPPPP..',
    '..PPP..PPP..',
    '..PPP..PPP..',
    '..PPP..PPP..',
    '..BBB..BBB..',
  ];
  static const _legsWalkA = [
    '..PPPPPPPP..',
    '..PPP..PPP..',
    '.PPP....PPP.',
    '.PPP....PPP.',
    '.BBB....BBB.',
  ];
  static const _legsWalkB = [
    '..PPPPPPPP..',
    '...PPPPPP...',
    '...PPPPPP...',
    '....PPPP....',
    '...BBBBBB...',
  ];
  static const _legsLong = [
    '..OOOOOOOO..',
    '..OOOOOOOO..',
    '..OOOOOOOO..',
    '..DDDDDDDD..',
    '...BB..BB...',
  ];
  // الكتاب بيد الشخصية وهي جالسة (صف 9 و 10 فوق الجسم). K = غلاف، W = ورق
  static const _book = [
    '.SKKKWWKKKS.',
    '..KKKWWKKK..',
  ];

  // أشكال الشعر وأغطية الرأس: H = لون الشعر، W = أبيض، K = أسود (عقال)
  static const _hair = <HairStyle, List<String>>{
    HairStyle.short: [
      '....HHHH....',
      '..HHHHHHHH..',
      '..HHHHHHHH..',
      '..H......H..',
    ],
    HairStyle.long: [
      '....HHHH....',
      '..HHHHHHHH..',
      '..HHHHHHHH..',
      '..H......H..',
      '..H......H..',
      '..H......H..',
      '..HH....HH..',
      '..HH....HH..',
    ],
    HairStyle.spiky: [
      '..H.HH.H.H..',
      '..HHHHHHHH..',
      '...HHHHHH...',
    ],
    HairStyle.bun: [
      '.....HH.....',
      '...HHHHHH...',
      '..HHHHHHHH..',
      '..H......H..',
    ],
    HairStyle.cap: [
      '............',
      '...HHHHHH...',
      '..HHHHHHHHHH',
      '..H.........',
    ],
    HairStyle.hijab: [
      '............',
      '...HHHHHH...',
      '..HHHHHHHH..',
      '..H......H..',
      '..H......H..',
      '..H......H..',
      '..HH....HH..',
      '..HHHHHHHH..',
    ],
    HairStyle.ghutra: [
      '............',
      '...KKKKKK...',
      '..WWWWWWWW..',
      '..W......W..',
      '..W......W..',
      '.WW......WW.',
      '.WW......WW.',
      '.WW......WW.',
    ],
  };

  static const _eye = Color(0xFF1B1B1F);
  static const _shoe = Color(0xFF2A211C);
  static const _ghutraWhite = Color(0xFFFAFAF7);
  static const _agal = Color(0xFF151515);
  static const _bookPages = Color(0xFFF5EBD0);
  static const _bookCovers = [Color(0xFF8C3B2E), Color(0xFF2E5C8C)];

  List<String> _bodyRows() {
    final o = avatar.outfitValue;
    final torso = pose == AvatarPose.cheering
        ? _torsoCheer
        : (o.hoodie ? _torsoHoodie : _torso);
    final List<String> legs;
    if (o.long) {
      legs = _legsLong;
    } else if (pose == AvatarPose.walkA) {
      legs = _legsWalkA;
    } else if (pose == AvatarPose.walkB) {
      legs = _legsWalkB;
    } else {
      legs = _legsStand;
    }
    return [..._head, ...torso, ...legs];
  }

  Color? _color(String c) {
    final o = avatar.outfitValue;
    switch (c) {
      case 'S':
        return avatar.skinColor;
      case 'E':
        return _eye;
      case 'O':
        return o.main;
      case 'D':
        return o.dark;
      case 'P':
        return o.pants;
      case 'B':
        return _shoe;
      case 'H':
        return avatar.hairColorValue;
      case 'W':
        return _ghutraWhite;
      case 'K':
        return _agal;
    }
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final px = size.width / gridW;
    final paint = Paint()..isAntiAlias = false;

    void drawRows(List<String> rows, int startRow, Color? Function(String) colorOf) {
      for (var r = 0; r < rows.length; r++) {
        final row = rows[r];
        for (var c = 0; c < row.length && c < gridW; c++) {
          final color = colorOf(row[c]);
          if (color == null) continue;
          paint.color = color;
          // +0.5 لتجنب الفراغات بين البكسلات عند التكبير
          canvas.drawRect(
              Rect.fromLTWH(c * px, (startRow + r) * px, px + 0.5, px + 0.5), paint);
        }
      }
    }

    drawRows(_bodyRows(), 0, _color);
    drawRows(_hair[avatar.hairStyle]!, 0, _color);

    if (pose == AvatarPose.sittingReading) {
      final cover = _bookCovers[avatar.outfit % _bookCovers.length];
      drawRows(_book, 9, (c) {
        switch (c) {
          case 'S':
            return avatar.skinColor;
          case 'K':
            return cover;
          case 'W':
            return pageFlip ? Color.lerp(_bookPages, cover, 0.25) : _bookPages;
        }
        return null;
      });
    }
  }

  @override
  bool shouldRepaint(PixelAvatarPainter old) =>
      old.avatar != avatar || old.pose != pose || old.pageFlip != pageFlip;
}

/// ويدجت جاهزة لعرض الشخصية بحجم بكسل محدد.
class PixelAvatar extends StatelessWidget {
  const PixelAvatar({
    super.key,
    required this.avatar,
    this.pixelSize = 4,
    this.pose = AvatarPose.standing,
    this.pageFlip = false,
  });

  final Avatar avatar;
  final double pixelSize;
  final AvatarPose pose;
  final bool pageFlip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: PixelAvatarPainter.gridW * pixelSize,
      height: PixelAvatarPainter.gridH * pixelSize,
      child: CustomPaint(
        painter: PixelAvatarPainter(avatar: avatar, pose: pose, pageFlip: pageFlip),
      ),
    );
  }
}
