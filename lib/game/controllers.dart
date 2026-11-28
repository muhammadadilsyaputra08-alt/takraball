import 'dart:math' as math;

import '../config/characters.dart';
import '../config/tuning.dart';
import 'sim.dart';

/// Input pemain dengan buffer (PRD §7, §12.7). UI hanya memanggil press*/hold*.
class PlayerInput implements IntentSource {
  bool holdLeft = false;
  bool holdRight = false;
  double _jump = 0, _kick = 0, _ult = 0, _counter = 0;

  void pressJump() => _jump = Tuning.inputBuffer;
  void pressKick() => _kick = Tuning.inputBuffer;
  void pressUlt() => _ult = 0.15; // PRD §9.2: input buffer 150 ms
  void pressCounter() => _counter = 0.10;

  void clear() {
    holdLeft = false;
    holdRight = false;
    _jump = _kick = _ult = _counter = 0;
  }

  @override
  Intent poll(MatchSim sim, Fighter me, Fighter other) {
    final it = Intent();
    it.axis = (holdRight ? 1.0 : 0.0) - (holdLeft ? 1.0 : 0.0);
    it.jump = _jump > 0;
    it.kick = _kick > 0;
    it.ult = _ult > 0;
    it.counter = _counter > 0;
    const dt = Tuning.dt;
    _jump = math.max(0, _jump - dt);
    _kick = math.max(0, _kick - dt);
    _ult = math.max(0, _ult - dt);
    _counter = math.max(0, _counter - dt);
    return it;
  }

  @override
  void consume(String key) {
    switch (key) {
      case 'jump':
        _jump = 0;
        break;
      case 'kick':
        _kick = 0;
        break;
      case 'ult':
        _ult = 0;
        break;
      case 'counter':
        _counter = 0;
        break;
    }
  }
}

/// Profil AI (PRD §13). Difficulty = kualitas keputusan, bukan power tersembunyi.
class AiProfile {
  const AiProfile({
    required this.id,
    required this.label,
    required this.reaction,
    required this.noise,
    required this.kickDelay,
    required this.counterChance,
    required this.counterJitter,
    required this.ultChance,
    required this.depthBias,
    required this.speedMul,
  });

  final String id;
  final String label;
  final double reaction; // detik
  final double noise; // meter
  final double kickDelay; // detik
  final double counterChance;
  final double counterJitter; // std detik
  final double ultChance;
  final double depthBias; // >0 dalam/agresif, <0 pendek/defensif
  final double speedMul;

  static const beginner = AiProfile(
      id: 'beginner', label: 'Beginner', reaction: 0.35, noise: 0.9,
      kickDelay: 0.12, counterChance: 0.10, counterJitter: 0.20,
      ultChance: 0.15, depthBias: -0.5, speedMul: 0.80);
  static const balanced = AiProfile(
      id: 'balanced', label: 'Balanced', reaction: 0.22, noise: 0.45,
      kickDelay: 0.05, counterChance: 0.30, counterJitter: 0.10,
      ultChance: 0.50, depthBias: 0.0, speedMul: 0.92);
  static const aggressive = AiProfile(
      id: 'aggressive', label: 'Aggressive', reaction: 0.18, noise: 0.50,
      kickDelay: 0.03, counterChance: 0.25, counterJitter: 0.10,
      ultChance: 0.70, depthBias: 1.0, speedMul: 1.0);
  static const defensive = AiProfile(
      id: 'defensive', label: 'Defensive', reaction: 0.20, noise: 0.35,
      kickDelay: 0.06, counterChance: 0.45, counterJitter: 0.08,
      ultChance: 0.40, depthBias: -1.0, speedMul: 0.95);
  static const counterSpecialist = AiProfile(
      id: 'counter', label: 'Counter Specialist', reaction: 0.20, noise: 0.40,
      kickDelay: 0.05, counterChance: 0.80, counterJitter: 0.045,
      ultChance: 0.40, depthBias: 0.0, speedMul: 0.95);
  static const technical = AiProfile(
      id: 'technical', label: 'Technical', reaction: 0.20, noise: 0.35,
      kickDelay: 0.05, counterChance: 0.35, counterJitter: 0.08,
      ultChance: 0.50, depthBias: 99.0, speedMul: 0.95);

  static const all = [
    beginner, balanced, aggressive, defensive, counterSpecialist, technical
  ];

  static AiProfile byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => balanced);

  /// Endless: makin sulit per wave, tetapi dibatasi (PRD §14.2).
  AiProfile scaled(int wave) {
    final k = math.min(wave - 1, 10) * 0.045;
    return AiProfile(
      id: id,
      label: label,
      reaction: math.max(0.12, reaction * (1.0 - k)),
      noise: math.max(0.18, noise * (1.0 - k)),
      kickDelay: kickDelay,
      counterChance: math.min(0.85, counterChance + k),
      counterJitter: math.max(0.04, counterJitter * (1.0 - k)),
      ultChance: ultChance,
      depthBias: depthBias,
      speedMul: math.min(1.0, speedMul + k * 0.3),
    );
  }
}

class _Snap {
  _Snap(this.t, this.x, this.y, this.vx, this.vy);
  final double t;
  final double x, y, vx, vy;
}

class AiController implements IntentSource {
  AiController(this.profile, {int seed = 7}) : _rng = math.Random(seed);

  final AiProfile profile;
  final math.Random _rng;
  final List<_Snap> _snap = [];
  double _noise = 0;
  double _noiseT = 0;
  double _serveT = 0;
  double _eligibleT = 0;
  double _ultThink = 0;
  int _lastAttackSide = -1;
  bool _wantCounter = false;
  double _counterJit = 0;
  double _cooldown = 0;

  double _g() =>
      (_rng.nextDouble() + _rng.nextDouble() + _rng.nextDouble() - 1.5) * 2.0;

  @override
  void consume(String key) {}

  @override
  Intent poll(MatchSim sim, Fighter me, Fighter other) {
    final it = Intent();
    const dt = Tuning.dt;
    _cooldown = math.max(0, _cooldown - dt);

    // Persepsi tertunda (reaction delay).
    _snap.add(_Snap(sim.time, sim.bx, sim.by, sim.bvx, sim.bvy));
    while (_snap.length > 1 && _snap[1].t <= sim.time - profile.reaction) {
      _snap.removeAt(0);
    }
    final s = _snap.first;

    _noiseT -= dt;
    if (_noiseT <= 0) {
      _noise = _g() * profile.noise;
      _noiseT = 0.7;
    }

    final home = me.side == 1 ? 13.3 : 4.7;

    // Serve.
    if (sim.phase == MatchPhase.serve) {
      if (sim.server == me.side) {
        _serveT += dt;
        if (_serveT > 0.7 + _rng.nextDouble() * 0.5) it.kick = true;
      }
      it.axis = _towards(me, home, 1.0);
      return it;
    }
    _serveT = 0;

    final onMine = (s.x - Tuning.netX) * me.facing < 0.5;
    final lastMine = sim.lastTouchSide == me.side;
    final pursue = onMine && (!lastMine || sim.touches[me.side] < 3);

    double targetX = home + _noise * 0.3;
    if (pursue) {
      const hc = 0.9;
      final disc = s.vy * s.vy + 2.0 * Tuning.gravity * (s.y - hc);
      double landX = s.x;
      if (disc > 0) {
        final t = (s.vy + math.sqrt(disc)) / Tuning.gravity;
        landX = s.x + s.vx * t;
      }
      targetX = landX - me.facing * 0.4 + _noise;
    }
    targetX = clampD(targetX, me.minX, me.maxX);
    it.axis = _towards(me, targetX, profile.speedMul);

    if (!onMine) {
      _eligibleT = 0;
    }

    // Counter.
    if (sim.attackSide == me.side) {
      if (_lastAttackSide != me.side) {
        _wantCounter = _rng.nextDouble() < profile.counterChance;
        _counterJit = _g() * profile.counterJitter;
      }
      if (_wantCounter && sim.counterReady(me)) {
        final tc = sim.timeToReach(me, Tuning.counterReach);
        final lead = me.atlas.clip('counter_good').contactAt;
        if (tc != null && tc - lead <= _counterJit) {
          it.counter = true;
          _wantCounter = false;
        }
      }
    }
    _lastAttackSide = sim.attackSide;

    if (!(onMine && sim.ballSpeed >= 0) || me.action != ActionKind.none) {
      return it;
    }

    // Ultimate.
    if (me.ultimateReady && sim.phase == MatchPhase.rally && onMine) {
      _ultThink += dt;
      if (_ultThink > 0.3) {
        _ultThink = 0;
        final lead = me.atlas.clip('ultimate').contactAt;
        final p = sim.predictBall(lead);
        final d = math.sqrt(math.pow(p[0] - (me.x + me.facing * 0.4), 2) +
            math.pow(p[1] - (me.y + 0.9), 2));
        if (d <= 1.5 && _rng.nextDouble() < profile.ultChance) {
          it.ult = true;
          return it;
        }
      }
    }

    // Tendangan.
    if (pursue && _cooldown <= 0) {
      const types = <String>['kick_low', 'kick_high', 'header'];
      const cx = <double>[0.55, 0.45, 0.15];
      const cy = <double>[0.30, 0.85, 1.50];
      const cr = <double>[0.50, 0.55, 0.50];
      var bestK = -1;
      var bestMargin = -99.0;
      for (var k = 0; k < 3; k++) {
        final lead = me.atlas.clip(types[k]).contactAt;
        final p = sim.predictBall(lead);
        final myY = math.max(
            0.0,
            me.y + me.vy * lead - 0.5 * Tuning.playerGravity * lead * lead);
        final d = math.sqrt(math.pow(p[0] - (me.x + me.facing * cx[k]), 2) +
            math.pow(p[1] - (myY + cy[k]), 2));
        final margin = (cr[k] + Tuning.ballR + 0.15) - d;
        if (margin > bestMargin) {
          bestMargin = margin;
          bestK = k;
        }
      }
      if (bestK >= 0 && bestMargin > 0 && p0Valid(sim)) {
        _eligibleT += dt;
        if (_eligibleT >= profile.kickDelay) {
          it.kick = true;
          it.kickType = bestK + 1;
          _eligibleT = 0;
          _cooldown = 0.35;
          _shape(it, me);
        }
      } else {
        _eligibleT = 0;
      }

      // Lompat untuk bola tinggi.
      if (me.grounded && !it.kick) {
        final p = sim.predictBall(0.35);
        if (p[1] > 1.8 &&
            (p[0] - me.x).abs() < 1.3 &&
            sim.by > 1.2 &&
            sim.bvy < 3.0) {
          it.jump = true;
        }
      }
    }
    return it;
  }

  bool p0Valid(MatchSim sim) => sim.phase == MatchPhase.rally;

  /// Arah tendangan lewat sumbu input (PRD §7: pemain/AI mengarahkan tendangan).
  void _shape(Intent it, Fighter me) {
    double bias = profile.depthBias;
    if (bias > 50) bias = (_rng.nextDouble() - 0.5) * 3.6; // technical: variasi
    if (bias > 0.6) {
      it.axis = me.facing;
    } else if (bias < -0.6) {
      it.axis = -me.facing;
    }
  }

  double _towards(Fighter me, double tx, double mul) {
    final dx = tx - me.x;
    if (dx.abs() < 0.08) return 0;
    return clampD(dx / 0.5, -1.0, 1.0) * mul;
  }
}
