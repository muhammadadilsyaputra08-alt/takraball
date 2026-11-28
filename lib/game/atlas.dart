import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flame/flame.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Satu klip animasi karakter, dibaca dari *_atlas.json (durasi per-frame,
/// PRD §11.13.4: jangan pakai FPS tetap).
class AnimClip {
  AnimClip({
    required this.name,
    required this.loop,
    required this.durations,
    required this.rects,
    required this.events,
  }) {
    var t = 0.0;
    starts = <double>[];
    for (final d in durations) {
      starts.add(t);
      t += d;
    }
    total = t;
    for (final e in events.entries) {
      final i = e.key;
      if (e.value.contains('contactWindowStarted')) windowStart = starts[i];
      if (e.value.contains('ballContact')) {
        contactAt = starts[i];
        windowEnd = starts[i] + durations[i] + 0.05;
      }
    }
    if (windowStart < 0 && contactAt >= 0) windowStart = contactAt;
  }

  final String name;
  final bool loop;
  final List<double> durations; // detik
  final List<ui.Rect> rects;
  final Map<int, List<String>> events;
  late final List<double> starts;
  late final double total;
  double windowStart = -1;
  double windowEnd = -1;
  double contactAt = -1;

  bool get hasContact => contactAt >= 0;

  int frameAt(double t) {
    if (loop) {
      final tt = total <= 0 ? 0.0 : t % total;
      return _idx(tt);
    }
    if (t >= total) return durations.length - 1;
    return _idx(t < 0 ? 0 : t);
  }

  int _idx(double t) {
    for (var i = durations.length - 1; i >= 0; i--) {
      if (t >= starts[i]) return i;
    }
    return 0;
  }
}

/// Data atlas tanpa gambar (dipakai simulasi & test).
class AtlasData {
  AtlasData(this.id, this.clips, this.ultimateStyle);
  final String id;
  final Map<String, AnimClip> clips;
  final String ultimateStyle;

  AnimClip clip(String n) => clips[n] ?? clips['idle']!;

  factory AtlasData.fromJson(Map<String, dynamic> j) {
    final anims = j['animations'] as Map<String, dynamic>;
    final clips = <String, AnimClip>{};
    for (final e in anims.entries) {
      final m = e.value as Map<String, dynamic>;
      final durs =
          (m['durationsMs'] as List).map((d) => (d as num) / 1000.0).toList();
      final rects = (m['rects'] as List).map((r) {
        final l = (r as List).cast<num>();
        return ui.Rect.fromLTWH(l[0].toDouble(), l[1].toDouble(),
            l[2].toDouble(), l[3].toDouble());
      }).toList();
      final ev = <int, List<String>>{};
      (m['events'] as Map<String, dynamic>).forEach((k, v) {
        ev[int.parse(k)] = (v as List).cast<String>();
      });
      clips[e.key] = AnimClip(
        name: e.key,
        loop: m['loop'] as bool,
        durations: durs,
        rects: rects,
        events: ev,
      );
    }
    return AtlasData(
        j['id'] as String, clips, (j['ultimateStyle'] as String?) ?? 'rush');
  }

  static final Map<String, AtlasData> _cache = {};

  static Future<AtlasData> load(String id) async {
    final c = _cache[id];
    if (c != null) return c;
    final raw = await rootBundle
        .loadString('assets/images/takraball/characters/$id/${id}_atlas.json');
    final d = AtlasData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    _cache[id] = d;
    return d;
  }
}

/// Atlas + sprite sheet untuk render.
class CharSprites {
  CharSprites(this.data, this.image);
  final AtlasData data;
  final ui.Image image;

  static final Map<String, CharSprites> _cache = {};

  static Future<CharSprites> load(String id) async {
    final c = _cache[id];
    if (c != null) return c;
    final data = await AtlasData.load(id);
    final img =
        await Flame.images.load('takraball/characters/$id/${id}_sheet.png');
    final s = CharSprites(data, img);
    _cache[id] = s;
    return s;
  }
}
