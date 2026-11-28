import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/flame.dart';
import 'package:flame/game.dart';
import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight, Shadow;
import 'package:flutter/foundation.dart' show ValueNotifier, VoidCallback;
import 'package:flutter/services.dart' show HapticFeedback;

import '../config/tuning.dart';
import 'atlas.dart';
import 'sim.dart';

/// Snapshot kecil untuk overlay Flutter (hindari rebuild per frame).
class UiSnapshot {
  const UiSnapshot({
    this.ultReady = false,
    this.ultPct = 0,
    this.counterPrompt = false,
    this.phase = MatchPhase.initializing,
    this.canServe = false,
    this.ultArmed = false,
  });
  final bool ultReady;
  final int ultPct; // 0..10
  final bool counterPrompt;
  final MatchPhase phase;
  final bool canServe;
  final bool ultArmed;

  @override
  bool operator ==(Object other) =>
      other is UiSnapshot &&
      other.ultReady == ultReady &&
      other.ultPct == ultPct &&
      other.counterPrompt == counterPrompt &&
      other.phase == phase &&
      other.canServe == canServe &&
      other.ultArmed == ultArmed;

  @override
  int get hashCode => Object.hash(ultReady, ultPct, counterPrompt, phase, canServe, ultArmed);
}

class _VfxDef {
  const _VfxDef(this.file, this.w, this.h, this.frames, this.stepMs);
  final String file;
  final double w, h;
  final int frames;
  final double stepMs;
}

const Map<String, _VfxDef> _vfxDefs = {
  'contact_flash': _VfxDef('contact_flash_5f.png', 32, 32, 5, 40),
  'good_accent': _VfxDef('good_accent_5f.png', 40, 40, 5, 50),
  'perfect_accent': _VfxDef('perfect_accent_6f.png', 48, 48, 6, 55),
  'ultimate_impact': _VfxDef('ultimate_impact_7f.png', 64, 64, 7, 50),
  'landing_dust': _VfxDef('landing_dust_6f.png', 32, 16, 6, 55),
  'point_effect': _VfxDef('point_effect_8f.png', 64, 64, 8, 60),
  'energy_full': _VfxDef('energy_full_8f.png', 32, 32, 8, 70),
  'ultimate_telegraph': _VfxDef('ultimate_telegraph_8f.png', 64, 64, 8, 80),
  'counter_ring': _VfxDef('counter_ring_12f.png', 48, 48, 12, 40),
};

class _Vfx {
  _Vfx(this.key, this.x, this.y, {this.tint});
  final String key;
  final double x, y; // logical px (pusat)
  final int? tint;
  double age = 0;
}

class _Trail {
  _Trail(this.x, this.y);
  final double x, y;
  double age = 0;
}

class TakraGame extends FlameGame {
  TakraGame({
    required this.sim,
    required this.leftSprites,
    required this.rightSprites,
    required this.stadium,
    required this.shakeScale,
    required this.leftName,
    required this.rightName,
    this.onMatchFinished,
    this.onSimEvent,
    this.lowVfx = false,
  });

  final MatchSim sim;
  final CharSprites leftSprites;
  final CharSprites rightSprites;
  final String stadium;
  final double shakeScale;
  final String leftName;
  final String rightName;
  final VoidCallback? onMatchFinished;
  final void Function(SimEvent e)? onSimEvent;
  final bool lowVfx; // kualitas VFX rendah: buang efek minor (PRD §21)

  final ValueNotifier<UiSnapshot> hud = ValueNotifier<UiSnapshot>(const UiSnapshot());

  bool gameReady = false;
  double _acc = 0;
  double _clock = 0;
  double _shakeT = 0;
  double _shakeAmp = 0;
  double _finishedT = 0;
  bool _finishCalled = false;
  double _ballAnim = 0;
  double _bannerT = 0;
  String _banner = '';
  int _stepCount = 0;

  final Map<String, ui.Image> _img = {};
  final List<_Vfx> _vfx = [];
  final List<_Trail> _trail = [];
  final ui.Paint _bgPaint = ui.Paint()..color = const ui.Color(0xFF0B0A18);
  final ui.Paint _shadowPaint = ui.Paint();
  final ui.Paint _px = ui.Paint()
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  // Posisi sebelumnya untuk interpolasi render.
  double _pbx = 0, _pby = 0;
  final List<double> _pfx = [0, 0];
  final List<double> _pfy = [0, 0];

  @override
  Future<void> onLoad() async {
    final names = <String, String>{
      'back': 'takraball/court/$stadium/back_wide.png',
      'crowd0': 'takraball/court/$stadium/crowd_wide_f0.png',
      'crowd1': 'takraball/court/$stadium/crowd_wide_f1.png',
      'floor': 'takraball/court/$stadium/floor_wide.png',
      'net': 'takraball/court/net_sway_4f.png',
      'ball': 'takraball/ball/ball_spin_8f.png',
      'shadow': 'takraball/ball/ball_shadows_3.png',
      'trail': 'takraball/ball/ball_trail_dots_4.png',
      'plate': 'takraball/ui/ui_hud_score_plate.png',
      'tplate': 'takraball/ui/ui_hud_timer_plate.png',
      'eframe': 'takraball/ui/ui_energy_frame.png',
      'eseg': 'takraball/ui/ui_energy_segments.png',
      'pips': 'takraball/ui/ui_touch_pips.png',
      'arrow': 'takraball/ui/ui_serve_arrow.png',
    };
    for (final e in names.entries) {
      _img[e.key] = await Flame.images.load(e.value);
    }
    for (final e in _vfxDefs.entries) {
      _img['vfx_${e.key}'] = await Flame.images.load('takraball/vfx/${e.value.file}');
    }
    _snapshotPrev();
    gameReady = true;
    sim.phase = MatchPhase.ready;
  }

  void _snapshotPrev() {
    _pbx = sim.bx;
    _pby = sim.by;
    for (var i = 0; i < 2; i++) {
      _pfx[i] = sim.fighters[i].x;
      _pfy[i] = sim.fighters[i].y;
    }
  }

  // ------------------------------------------------------------------ update

  @override
  void update(double dt) {
    super.update(dt);
    if (!gameReady) return;
    _clock += dt;
    final d = math.min(dt, Tuning.maxFrameDelta);
    if (sim.phase == MatchPhase.paused) {
      _publishUi();
      return;
    }
    _acc += d;
    while (_acc >= Tuning.dt) {
      _snapshotPrev();
      sim.step();
      _stepCount++;
      if (sim.phase == MatchPhase.finished) sim.tickCosmetics();
      _handleEvents(sim.drain());
      if (_stepCount % 2 == 0 && sim.ballSpeed > 8 && sim.phase == MatchPhase.rally) {
        _trail.add(_Trail(sim.bx * Tuning.ppm, Tuning.floorLogicalY - sim.by * Tuning.ppm));
        if (_trail.length > 6) _trail.removeAt(0);
      }
      _acc -= Tuning.dt;
    }
    for (final t in _trail) {
      t.age += d;
    }
    _trail.removeWhere((t) => t.age > 0.25);
    for (final v in _vfx) {
      v.age += d;
    }
    _vfx.removeWhere((v) => v.age > _vfxLife(v));
    _ballAnim += d * (0.6 + sim.ballSpeed / 9.0);
    if (_shakeT > 0) _shakeT -= d;
    if (_bannerT > 0) _bannerT -= d;

    if (sim.phase == MatchPhase.finished) {
      _finishedT += d;
      if (_finishedT > 1.8 && !_finishCalled) {
        _finishCalled = true;
        onMatchFinished?.call();
      }
    }
    _publishUi();
  }

  double _vfxLife(_Vfx v) {
    final def = _vfxDefs[v.key]!;
    if (v.key == 'energy_full') return 1.2;
    return def.frames * def.stepMs / 1000.0;
  }

  void _publishUi() {
    final p = sim.left;
    final snap = UiSnapshot(
      ultReady: p.ultimateReady,
      ultPct: (p.energy / 10).floor().clamp(0, 10),
      counterPrompt: sim.counterRingFrame >= 0,
      phase: sim.phase,
      canServe: sim.phase == MatchPhase.serve && sim.server == 0,
      ultArmed: p.ultArmed,
    );
    if (hud.value != snap) hud.value = snap;
  }

  double _px2(double m) => m * Tuning.ppm;
  double _py2(double m) => Tuning.floorLogicalY - m * Tuning.ppm;

  void _addVfx(String key, double mx, double my, {int? tint}) {
    if (lowVfx &&
        (key == 'landing_dust' || key == 'contact_flash' || key == 'energy_full')) {
      return;
    }
    _vfx.add(_Vfx(key, _px2(mx), _py2(my), tint: tint));
  }

  void _shake(double amp) {
    if (shakeScale <= 0) return;
    _shakeAmp = amp * shakeScale;
    _shakeT = 0.22;
  }

  void _handleEvents(List<SimEvent> evs) {
    for (final e in evs) {
      onSimEvent?.call(e);
      switch (e.kind) {
        case EvKind.contact:
          _addVfx('contact_flash', e.x, e.y);
          break;
        case EvKind.ultimateHit:
          _addVfx('ultimate_impact', e.x, e.y);
          _shake(5);
          break;
        case EvKind.counterGood:
          _addVfx('good_accent', e.x, e.y);
          _shake(2);
          break;
        case EvKind.counterPerfect:
          _addVfx('perfect_accent', e.x, e.y);
          _shake(4);
          HapticFeedback.lightImpact();
          break;
        case EvKind.landing:
          _addVfx('landing_dust', e.x, 0.15);
          break;
        case EvKind.point:
          _addVfx('point_effect', e.x.clamp(0.5, 17.5), 0.6);
          _shake(3);
          HapticFeedback.mediumImpact();
          _banner = e.side == 0 ? 'POINT!' : 'POINT LAWAN';
          _bannerT = 1.2;
          break;
        case EvKind.energyFull:
          _addVfx('energy_full', e.x, e.y + 2.9);
          break;
        case EvKind.ultimateArm:
          if (e.side == 0) {
            _banner = 'ULTIMATE AKTIF!';
            _bannerT = 0.9;
          }
          break;
        case EvKind.suddenDeath:
          _banner = 'SUDDEN DEATH';
          _bannerT = 1.6;
          break;
        case EvKind.fault:
          _banner = 'FAULT';
          _bannerT = 1.0;
          break;
        case EvKind.ultimateStart:
          _banner = '';
          break;
        default:
          break;
      }
    }
  }

  // ------------------------------------------------------------------ render

  void _blit(ui.Canvas c, ui.Image img, ui.Rect src, ui.Rect dst, [ui.Paint? p]) {
    c.drawImageRect(img, src, dst, p ?? _px);
  }

  final Map<String, TextPainter> _tpCache = {};

  void _text(ui.Canvas c, String s, double cx, double cy, double size,
      {int color = 0xFFFFFFFF, bool bold = true}) {
    final key = '$s|$size|$color|$bold';
    var tp = _tpCache[key];
    if (tp == null) {
      if (_tpCache.length > 80) _tpCache.clear();
      tp = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            color: ui.Color(color),
            fontSize: size,
            fontWeight: bold ? FontWeight.w900 : FontWeight.w500,
            fontFamily: 'monospace',
            shadows: const [Shadow(color: ui.Color(0xFF16122B), offset: ui.Offset(1.5, 1.5))],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      _tpCache[key] = tp;
    }
    tp.paint(c, ui.Offset(cx - tp.width / 2, cy - tp.height / 2));
  }

  @override
  void onRemove() {
    for (final t in _tpCache.values) {
      t.dispose();
    }
    _tpCache.clear();
    super.onRemove();
  }

  @override
  void render(ui.Canvas canvas) {
    super.render(canvas);
    final w = size.x;
    final h = size.y;
    canvas.drawRect(ui.Rect.fromLTWH(0, 0, w, h), _bgPaint);
    if (!gameReady) return;

    final s = math.min(w / Tuning.viewW, h / Tuning.viewH);
    final ox = (w - Tuning.viewW * s) / 2;
    final oy = (h - Tuning.viewH * s) / 2;
    _drawFill(canvas, w, h, s, ox, oy);
    canvas.save();
    canvas.translate(ox, oy);
    canvas.scale(s, s);
    canvas.clipRect(const ui.Rect.fromLTWH(0, 0, Tuning.viewW, Tuning.viewH));
    _drawBg(canvas);

    // Koordinat dunia (court = 0..900) -> geser ke kamera zoom-out.
    canvas.save();
    canvas.translate(-Tuning.viewX, -Tuning.viewY);
    if (_shakeT > 0) {
      final k = _shakeT / 0.22;
      canvas.translate(math.sin(_clock * 90) * _shakeAmp * k, math.cos(_clock * 77) * _shakeAmp * k);
    }
    final a = (_acc / Tuning.dt).clamp(0.0, 1.0);
    _drawShadows(canvas, a);
    _drawNetFront(canvas);
    for (var i = 0; i < 2; i++) {
      _drawFighter(canvas, i, a);
    }
    _drawBall(canvas, a);
    _drawBallOffscreen(canvas, a);
    _drawVfx(canvas);
    _drawPrompts(canvas);
    canvas.restore();
    _drawHud(canvas);
    canvas.restore();
  }

  /// Isi area di luar kamera (layar lebih lebar/tinggi dari rasio 1200:540)
  /// dengan mirror latar / baris tepi, sehingga tidak ada area kosong.
  void _drawFill(ui.Canvas c, double w, double h, double s, double ox, double oy) {
    if (ox > 0.5) {
      for (final side in const [-1, 1]) {
        c.save();
        c.clipRect(side < 0
            ? ui.Rect.fromLTWH(0, 0, ox, h)
            : ui.Rect.fromLTWH(w - ox, 0, ox, h));
        c.translate(side < 0 ? ox : ox + Tuning.viewW * s, oy);
        c.scale(-s, s);
        _drawBg(c);
        c.restore();
      }
    }
    if (oy > 0.5) {
      final bk = _img['back']!;
      final fl = _img['floor']!;
      c.drawImageRect(
          bk,
          ui.Rect.fromLTWH(0, 0, bk.width.toDouble(), 1),
          ui.Rect.fromLTWH(0, 0, w, oy + 1),
          _px);
      c.drawImageRect(
          fl,
          ui.Rect.fromLTWH(0, fl.height - 1.0, fl.width.toDouble(), 1),
          ui.Rect.fromLTWH(0, h - oy - 1, w, oy + 1),
          _px);
    }
  }

  /// Latar lebar (koordinat lokal kamera 0..viewW x 0..viewH).
  void _drawBg(ui.Canvas c) {
    const dst = ui.Rect.fromLTWH(0, 0, Tuning.viewW, Tuning.viewH);
    final back = _img['back']!;
    _blit(c, back, ui.Rect.fromLTWH(0, 0, back.width.toDouble(), back.height.toDouble()), dst);
    final crowd = _img[((_clock / 0.5).floor() % 2 == 0) ? 'crowd0' : 'crowd1']!;
    _blit(c, crowd, ui.Rect.fromLTWH(0, 0, crowd.width.toDouble(), crowd.height.toDouble()), dst);
    final fl = _img['floor']!;
    _blit(c, fl, ui.Rect.fromLTWH(0, 0, fl.width.toDouble(), fl.height.toDouble()), dst);
  }

  /// Penanda bola saat melambung di atas batas kamera.
  void _drawBallOffscreen(ui.Canvas c, double a) {
    final by = Tuning.floorLogicalY - _lerp(_pby, sim.by, a) * Tuning.ppm;
    if (by > Tuning.viewY + 6) return;
    final bx = (_lerp(_pbx, sim.bx, a) * Tuning.ppm)
        .clamp(Tuning.viewX + 14.0, Tuning.viewX + Tuning.viewW - 14.0);
    final y = Tuning.viewY + 10;
    final im = _img['ball']!;
    _blit(c, im, const ui.Rect.fromLTWH(0, 0, 10, 10),
        ui.Rect.fromCenter(center: ui.Offset(bx, y + 8), width: 16, height: 16));
    final path = ui.Path()
      ..moveTo(bx - 6, y + 20)
      ..lineTo(bx + 6, y + 20)
      ..lineTo(bx, y + 28)
      ..close();
    c.drawPath(path, _shadowPaint..color = const ui.Color(0xCCFFD54A));
  }

  void _drawNetFront(ui.Canvas c) {
    final im = _img['net']!;
    final f = (_clock / 0.25).floor() % 4;
    final src = ui.Rect.fromLTWH(f * 10.0, 0, 10, 44);
    const nx = Tuning.netX * Tuning.ppm;
    // pivot (5,43) art px -> dasar net di lantai.
    final dst = ui.Rect.fromLTWH(nx - 10, Tuning.floorLogicalY - 86, 20, 88);
    _blit(c, im, src, dst);
  }

  void _drawShadows(ui.Canvas c, double a) {
    final bx = _lerp(_pbx, sim.bx, a);
    final by = _lerp(_pby, sim.by, a);
    final im = _img['shadow']!;
    final idx = by < 1.5 ? 0 : (by < 3.0 ? 1 : 2);
    final dst = ui.Rect.fromLTWH(bx * Tuning.ppm - 12, Tuning.floorLogicalY - 4, 24, 10);
    _blit(c, im, ui.Rect.fromLTWH(idx * 12.0, 0, 12, 5), dst);
    for (var i = 0; i < 2; i++) {
      final f = sim.fighters[i];
      final fx = _lerp(_pfx[i], f.x, a);
      final fy = _lerp(_pfy[i], f.y, a);
      final sc = 1.0 / (1.0 + fy * 0.5);
      final p = _shadowPaint..color = ui.Color.fromARGB((70 * sc).round(), 10, 8, 30);
      c.drawOval(
          ui.Rect.fromCenter(
              center: ui.Offset(fx * Tuning.ppm, Tuning.floorLogicalY + 2),
              width: 52 * sc,
              height: 10 * sc),
          p);
    }
  }

  void _drawFighter(ui.Canvas c, int i, double a) {
    final f = sim.fighters[i];
    final spr = i == 0 ? leftSprites : rightSprites;
    final clip = spr.data.clip(f.anim);
    final fr = clip.frameAt(f.animT);
    final src = clip.rects[fr.clamp(0, clip.rects.length - 1)];
    final fx = _lerp(_pfx[i], f.x, a) * Tuning.ppm;
    final fy = Tuning.floorLogicalY - _lerp(_pfy[i], f.y, a) * Tuning.ppm;

    // Aura telegraph Ultimate (PRD §9.8).
    if (f.ultArmed ||
        (f.action == ActionKind.ultimate &&
            f.actionT < spr.data.clip('ultimate').contactAt + 0.25)) {
      final def = _vfxDefs['ultimate_telegraph']!;
      final fi = (_clock * 1000 / def.stepMs).floor() % def.frames;
      final paint = ui.Paint()
        ..filterQuality = ui.FilterQuality.none
        ..isAntiAlias = false
        ..colorFilter = ui.ColorFilter.mode(ui.Color(f.def.auraColor), ui.BlendMode.modulate);
      _blit(
          c,
          _img['vfx_ultimate_telegraph']!,
          ui.Rect.fromLTWH(fi * def.w, 0, def.w, def.h),
          ui.Rect.fromCenter(center: ui.Offset(fx, fy - 56), width: 128, height: 128),
          paint);
    }

    c.save();
    c.translate(fx, fy);
    if (f.facing < 0) c.scale(-1, 1);
    // pivot (32,58) art px -> (64,116) logical.
    _blit(c, spr.image, src, const ui.Rect.fromLTWH(-64, -116, 128, 128));
    c.restore();
  }

  void _drawBall(ui.Canvas c, double a) {
    // Trail
    final ti = _img['trail']!;
    for (final t in _trail) {
      final idx = (t.age / 0.25 * 4).floor().clamp(0, 3);
      _blit(c, ti, ui.Rect.fromLTWH(idx * 12.0, 0, 12, 12),
          ui.Rect.fromCenter(center: ui.Offset(t.x, t.y), width: 24, height: 24));
    }
    final bx = _lerp(_pbx, sim.bx, a) * Tuning.ppm;
    final by = Tuning.floorLogicalY - _lerp(_pby, sim.by, a) * Tuning.ppm;
    final im = _img['ball']!;
    var f = (_ballAnim / 0.05).floor() % 8;
    if (sim.bvx < 0) f = 7 - f;
    _blit(c, im, ui.Rect.fromLTWH(f * 10.0, 0, 10, 10),
        ui.Rect.fromCenter(center: ui.Offset(bx, by), width: 20, height: 20));
  }

  void _drawVfx(ui.Canvas c) {
    for (final v in _vfx) {
      final def = _vfxDefs[v.key]!;
      var fi = (v.age * 1000 / def.stepMs).floor();
      if (v.key == 'energy_full') fi = fi % def.frames;
      if (fi >= def.frames) fi = def.frames - 1;
      final dst = ui.Rect.fromCenter(
          center: ui.Offset(v.x, v.y), width: def.w * 2, height: def.h * 2);
      _blit(c, _img['vfx_${v.key}']!, ui.Rect.fromLTWH(fi * def.w, 0, def.w, def.h), dst);
    }
    // Ring counter mengikuti pemain.
    final rf = sim.counterRingFrame;
    if (rf >= 0) {
      final def = _vfxDefs['counter_ring']!;
      final p = sim.left;
      final cx = (p.x + 0.3) * Tuning.ppm;
      final cy = Tuning.floorLogicalY - (p.y + 1.0) * Tuning.ppm;
      _blit(c, _img['vfx_counter_ring']!, ui.Rect.fromLTWH(rf * def.w, 0, def.w, def.h),
          ui.Rect.fromCenter(center: ui.Offset(cx, cy), width: 96, height: 96));
    }
    // Indikator energy penuh pemain.
    if (sim.left.ultimateReady && !sim.left.ultArmed && sim.phase != MatchPhase.finished) {
      final def = _vfxDefs['energy_full']!;
      final fi = (_clock * 1000 / def.stepMs).floor() % def.frames;
      final p = sim.left;
      _blit(
          c,
          _img['vfx_energy_full']!,
          ui.Rect.fromLTWH(fi * def.w, 0, def.w, def.h),
          ui.Rect.fromCenter(
              center: ui.Offset(p.x * Tuning.ppm, Tuning.floorLogicalY - (p.y + 2.9) * Tuning.ppm),
              width: 48,
              height: 48));
    }
  }

  void _drawHud(ui.Canvas c) {
    // HUD menempel di atas layar; x disejajarkan dengan court (offset kamera).
    c.save();
    c.translate(-Tuning.viewX, 0);
    // Plat skor kiri/kanan + timer.
    final plate = _img['plate']!;
    const ps = ui.Rect.fromLTWH(0, 0, 96, 24);
    _blit(c, plate, ps, const ui.Rect.fromLTWH(16, 10, 192, 48));
    _blit(c, plate, ps, const ui.Rect.fromLTWH(Tuning.logicalW - 16 - 192, 10, 192, 48));
    final tp = _img['tplate']!;
    _blit(c, tp, const ui.Rect.fromLTWH(0, 0, 48, 20), const ui.Rect.fromLTWH(450 - 48, 10, 96, 40));

    _text(c, leftName.toUpperCase(), 16 + 60, 34, 14, color: 0xFFF4EFE6);
    _text(c, '${sim.scores[0]}', 16 + 160, 34, 28, color: 0xFFFFD54A);
    _text(c, rightName.toUpperCase(), Tuning.logicalW - 16 - 192 + 132, 34, 14, color: 0xFFF4EFE6);
    _text(c, '${sim.scores[1]}', Tuning.logicalW - 16 - 192 + 32, 34, 28, color: 0xFFFFD54A);

    String timer;
    if (sim.cfg.training) {
      timer = 'TRAIN';
    } else if (sim.suddenDeath) {
      timer = 'SD';
    } else {
      timer = sim.timeLeft.ceil().toString();
    }
    _text(c, timer, 450, 30, timer.length > 3 ? 14 : 24, color: 0xFFFFFFFF);

    // Energy bar (10 segmen @ 6 art px).
    final ef = _img['eframe']!;
    final es = _img['eseg']!;
    for (var side = 0; side < 2; side++) {
      final x0 = side == 0 ? 16.0 : Tuning.logicalW - 16 - 128;
      _blit(c, ef, const ui.Rect.fromLTWH(0, 0, 64, 12), ui.Rect.fromLTWH(x0, 62, 128, 24));
      final e = sim.fighters[side].energy;
      final full = e >= Tuning.energyMax - 0.001;
      final filled = full ? 10 : (e / 10).floor();
      for (var i = 0; i < 10; i++) {
        final idx = full ? 2 : (i < filled ? 1 : 0);
        _blit(c, es, ui.Rect.fromLTWH(idx * 6.0, 0, 6, 6),
            ui.Rect.fromLTWH(x0 + 4 + i * 12.0, 62 + 6, 12, 12));
      }
    }

    // Touch pips.
    final pips = _img['pips']!;
    for (var side = 0; side < 2; side++) {
      final x0 = side == 0 ? 16.0 : Tuning.logicalW - 16 - 48;
      for (var i = 0; i < 3; i++) {
        final t = sim.touches[side];
        final idx = t > i ? (i == 2 ? 2 : 1) : 0;
        _blit(c, pips, ui.Rect.fromLTWH(idx * 8.0, 0, 8, 8),
            ui.Rect.fromLTWH(x0 + i * 20.0, 92, 16, 16));
      }
    }

    c.restore();
  }

  /// Prompt dalam dunia (panah serve, SIAP!, banner).
  void _drawPrompts(ui.Canvas c) {
    // Indikator serve.
    if (sim.phase == MatchPhase.serve) {
      final s = sim.fighters[sim.server];
      final ar = _img['arrow']!;
      final fi = (_clock / 0.18).floor() % 3;
      _blit(c, ar, ui.Rect.fromLTWH(fi * 14.0, 0, 14, 18),
          ui.Rect.fromCenter(
              center: ui.Offset(s.x * Tuning.ppm, Tuning.floorLogicalY - 3.0 * Tuning.ppm),
              width: 28,
              height: 36));
      if (sim.server == 0) {
        _text(c, 'SERVE: tekan KICK', 450, 150, 20, color: 0xFFFFD54A);
      }
    }
    if (sim.phase == MatchPhase.ready) {
      _text(c, 'SIAP!', 450, 150, 36, color: 0xFFFFFFFF);
    }
    if (_bannerT > 0 && _banner.isNotEmpty) {
      _text(c, _banner, 450, 130, 34, color: 0xFFFFD54A);
    }
  }

  double _lerp(double a, double b, double t) => a + (b - a) * t;
}
