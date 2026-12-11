import 'dart:io' show Platform;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// وين تركّز: نفس المكتبة بأوقات وأجواء مختلفة (كل وحدة رندر Blender).
enum Place {
  night('الليل', '🌙', 'assets/library/bg.jpg'),
  sunset('الغروب', '🌅', 'assets/library/bg_sunset.jpg'),
  rain('ليلة مطر', '🌧️', 'assets/library/bg_rain.jpg');

  const Place(this.label, this.emoji, this.background);
  final String label;
  final String emoji;
  final String background;
}

/// صوت الخلفية (مولّد بالكود: tools/audio/make_sounds.py).
enum Ambient {
  off('بدون', '🔇', null),
  library('مكتبة', '📖', 'library'),
  rain('مطر', '🌧️', 'rain'),
  fire('مدفأة', '🔥', 'fire'),
  brown('هدوء', '🌊', 'brown');

  const Ambient(this.label, this.emoji, this.file);
  final String label;
  final String emoji;
  final String? file;
}

enum Effect { sit, success, burn }

@immutable
class AmbienceSettings {
  const AmbienceSettings({this.place = Place.night, this.ambient = Ambient.off, this.effects = true, this.volume = 0.6});

  final Place place;
  final Ambient ambient;
  final bool effects;
  final double volume;

  AmbienceSettings copyWith({Place? place, Ambient? ambient, bool? effects, double? volume}) => AmbienceSettings(
        place: place ?? this.place,
        ambient: ambient ?? this.ambient,
        effects: effects ?? this.effects,
        volume: volume ?? this.volume,
      );
}

/// يشغّل الأصوات. ما يسوي شي داخل الاختبارات (ما فيه منصة صوت).
class SoundService {
  SoundService();

  static bool get _available => kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

  AudioPlayer? _loop;
  AudioPlayer? _fx;
  String? _playing;

  Future<void> setAmbient(Ambient a, double volume) async {
    if (!_available) return;
    try {
      final file = a.file;
      if (file == null) {
        await _loop?.stop();
        _playing = null;
        return;
      }
      final p = _loop ??= AudioPlayer(playerId: 'ambient');
      await p.setVolume(volume);
      if (_playing == file) return;
      _playing = file;
      await p.setReleaseMode(ReleaseMode.loop);
      await p.play(AssetSource('sounds/$file.mp3'), volume: volume);
    } catch (e) {
      debugPrint('ambient: $e');
    }
  }

  Future<void> setVolume(double v) async {
    if (!_available) return;
    try {
      await _loop?.setVolume(v);
    } catch (_) {}
  }

  Future<void> play(Effect e) async {
    if (!_available) return;
    try {
      final p = _fx ??= AudioPlayer(playerId: 'fx');
      await p.play(AssetSource('sounds/${e.name}.mp3'), volume: 0.8);
    } catch (err) {
      debugPrint('fx: $err');
    }
  }

  /// يوقف صوت الخلفية (مثلًا لما تطلع من المكتبة).
  Future<void> pause() async {
    if (!_available) return;
    try {
      await _loop?.pause();
      _playing = null;
    } catch (_) {}
  }
}

final soundServiceProvider = Provider<SoundService>((_) => SoundService());

/// الإعدادات (تنحفظ على الجهاز).
class AmbienceController extends Notifier<AmbienceSettings> {
  static const _kPlace = 'ambience.place', _kAmbient = 'ambience.sound', _kFx = 'ambience.fx', _kVol = 'ambience.vol';

  @override
  AmbienceSettings build() {
    _load();
    return const AmbienceSettings();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      state = AmbienceSettings(
        place: Place.values.asNameMap()[p.getString(_kPlace)] ?? Place.night,
        ambient: Ambient.values.asNameMap()[p.getString(_kAmbient)] ?? Ambient.off,
        effects: p.getBool(_kFx) ?? true,
        volume: p.getDouble(_kVol) ?? 0.6,
      );
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kPlace, state.place.name);
      await p.setString(_kAmbient, state.ambient.name);
      await p.setBool(_kFx, state.effects);
      await p.setDouble(_kVol, state.volume);
    } catch (_) {}
  }

  void setPlace(Place v) {
    state = state.copyWith(place: v);
    _save();
  }

  void setAmbient(Ambient v) {
    state = state.copyWith(ambient: v);
    _save();
  }

  void setEffects(bool v) {
    state = state.copyWith(effects: v);
    _save();
  }

  void setVolume(double v) {
    state = state.copyWith(volume: v);
    _save();
  }
}

final ambienceProvider = NotifierProvider<AmbienceController, AmbienceSettings>(AmbienceController.new);
