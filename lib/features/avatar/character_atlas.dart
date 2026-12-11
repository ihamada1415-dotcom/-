import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:material_ui/material_ui.dart';

import 'avatar_model.dart';

/// صور الشخصيات الثلاثية الأبعاد (مرسومة في Blender: tools/blender/human.py).
///
/// كل إطار (يكتب، يقرأ، يمشي...) مقسوم طبقات: بشرة، عيون، شعر لكل ستايل،
/// لبس لكل نوع... الطبقات الملوّنة مرسومة رمادي، والتطبيق يضربها باللون
/// (لون البشرة، الشعر، اللبس)، فأي تركيبة تطلع بدون ما نرسم كل الاحتمالات.
///
/// الإحداثيات بوحدات رسام الشخصية (صندوق 100×150، طرف الطاولة عند 104).
class CharacterAtlas extends ChangeNotifier {
  CharacterAtlas._();
  static final instance = CharacterAtlas._();

  /// كل جنس له أطلس لحاله: assets/characters/m/ (ولد) و f/ (بنت).
  static const dir = 'assets/characters/';

  bool _ready = false;
  bool _loading = false;
  bool get ready => _ready;

  final _sheets = <Gender, _Sheet>{};

  /// يحمّل الأطالس مرة وحدة. لو فشل (مثلًا الملفات مو موجودة) يبقى الرسم الفيكتور.
  Future<void> load([AssetBundle? bundle]) async {
    if (_ready || _loading) return;
    _loading = true;
    final b = bundle ?? rootBundle;
    try {
      await Future.wait([
        for (final g in Gender.values)
          _Sheet.load(b, '$dir${g == Gender.boy ? 'm' : 'f'}/').then((s) => _sheets[g] = s),
      ]);
      _ready = true;
      notifyListeners();
    } catch (e) {
      debugPrint('CharacterAtlas: $e');
    } finally {
      _loading = false;
    }
  }

  bool frameHasTable(String frame) => _sheets[Gender.boy]?.frames[frame] ?? false;
  bool hasFrame(String frame) => _sheets[Gender.boy]?.frames.containsKey(frame) ?? false;

  static String outfitKey(Avatar a) {
    final kind = a.outfitValue.kind;
    // لبس البنت: التيشيرت أكمامه طويلة
    if (kind == OutfitKind.tee && !a.isBoy) return 'teeLong';
    return kind.name;
  }

  /// يرسم [frame] للشخصية [a] بوحدات الصندوق 100×150.
  void paint(
    Canvas canvas,
    Avatar a, {
    required String frame,
    required bool blink,
    required Color? coverColor,
    bool flip = false,
  }) {
    final sheet = _sheets[a.gender];
    if (!_ready || sheet == null) return;
    final style = a.hairStyle.name;
    final outfit = outfitKey(a);
    final skin = a.skinColor;
    final hair = a.hairColorValue;
    final cloth = a.outfitValue.color;
    canvas.save();
    if (flip) {
      canvas.translate(100, 0);
      canvas.scale(-1, 1);
    }
    void layer(String name, [Color? tint]) {
      final l = sheet.layers[name];
      final r = l?.rects[frame];
      if (l == null || r == null) return;
      final dst = Rect.fromLTWH(
        sheet.origin.dx + r.offset.dx / sheet.ppu,
        sheet.origin.dy + r.offset.dy / sheet.ppu,
        r.src.width / sheet.ppu,
        r.src.height / sheet.ppu,
      );
      final p = Paint()..filterQuality = FilterQuality.medium;
      if (tint != null) p.colorFilter = ColorFilter.mode(tint, BlendMode.modulate);
      canvas.drawImageRect(l.image, r.src, dst, p);
    }

    final covered = a.hairStyle == HairStyle.hijab || a.hairStyle == HairStyle.ghutra;
    layer('shadow');
    layer('hairB_$style', hair);
    layer('skin', skin);
    layer('legs');
    layer('eyes');
    if (blink) layer('lids', skin);
    layer('brows', hair);
    if (a.hasBeard) layer('beard', hair);
    layer('props');
    layer('outfit_$outfit', cloth);
    layer('outfitFixed_$outfit');
    if (!covered) layer('hairF_$style', hair);
    layer('cover_$style', coverColor);
    layer('coverFixed_$style');
    canvas.restore();
  }
}

class _Sheet {
  _Sheet(this.ppu, this.origin, this.frames, this.layers);
  final double ppu;
  final Offset origin;
  final Map<String, bool> frames; // الإطار ← فيه holdout للطاولة؟
  final Map<String, _Layer> layers;

  static Future<_Sheet> load(AssetBundle b, String dir) async {
    final meta = jsonDecode(await b.loadString('${dir}characters.json')) as Map<String, dynamic>;
    final o = (meta['origin'] as List).cast<num>();
    final frames = <String, bool>{};
    (meta['frames'] as Map<String, dynamic>).forEach((k, v) => frames[k] = (v as Map)['table'] == true);
    final layers = <String, _Layer>{};
    await Future.wait((meta['layers'] as Map<String, dynamic>).entries.map((e) async {
      final m = e.value as Map<String, dynamic>;
      final data = await b.load('$dir${m['file']}');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final img = (await codec.getNextFrame()).image;
      final rects = <String, _Rect>{};
      (m['rects'] as Map<String, dynamic>).forEach((f, r) {
        final l = (r as List).cast<num>().map((n) => n.toDouble()).toList();
        rects[f] = _Rect(Rect.fromLTWH(l[0], l[1], l[2], l[3]), Offset(l[4], l[5]));
      });
      layers[e.key] = _Layer(img, rects);
    }));
    return _Sheet((meta['pxPerUnit'] as num).toDouble(), Offset(o[0].toDouble(), o[1].toDouble()), frames, layers);
  }
}

class _Layer {
  _Layer(this.image, this.rects);
  final ui.Image image;
  final Map<String, _Rect> rects;
}

class _Rect {
  const _Rect(this.src, this.offset);
  final Rect src;
  final Offset offset;
}
