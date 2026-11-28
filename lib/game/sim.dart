import 'dart:math' as math;

import '../config/characters.dart';
import '../config/tuning.dart';
import 'atlas.dart';
import 'shot_solver.dart';

/// State machine eksplisit (PRD §19.1). Sudden Death = flag [MatchSim.suddenDeath]
/// pada fase serve/rally.
enum MatchPhase { initializing, ready, serve, rally, pointPause, finished, paused }

enum ActionKind { none, kick, ultimate, counter }

enum EvKind {
  contact,
  jump,
  landing,
  point,
  counterGood,
  counterPerfect,
  ultimateArm,
  ultimateStart,
  ultimateHit,
  ultimateWhiff,
  energyFull,
  serveHit,
  netHit,
  crossNet,
  fault,
  matchEnd,
  recovery,
  suddenDeath,
}

class SimEvent {
  SimEvent(this.kind, this.side, this.x, this.y, [this.tag = '']);
  final EvKind kind;
  final int side;
  final double x; // meter
  final double y;
  final String tag;
}

/// Niat input per tick (PRD §12.10 readBufferedInput -> updateCharacterIntent).
class Intent {
  double axis = 0;
  bool jump = false;
  bool kick = false;
  bool ult = false;
  bool counter = false;
  int kickType = 0; // 0 auto, 1 low, 2 mid, 3 header
}

abstract class IntentSource {
  Intent poll(MatchSim sim, Fighter me, Fighter other);
  void consume(String key);
}

class MatchStats {
  int jumps = 0;
  int kicks = 0;
  int legalTouches = 0;
  int aerialContacts = 0;
  int receives = 0;
  int points = 0;
  int goodCounters = 0;
  int perfectCounters = 0;
  int ultimates = 0;
  int faults = 0;
  int longestRally = 0;
  bool energyFilled = false;
}

class MatchConfig {
  const MatchConfig({
    this.durationSec = Tuning.defaultDuration,
    this.training = false,
    this.targetPoints = 0,
    this.label = '',
    this.handFault = false,
  });
  final int durationSec;
  final bool training;
  final int targetPoints; // 0 = tanpa target
  final bool handFault; // PRD §6.2: kontak tangan/lengan = fault (opsional)
  final String label;
}

double _hyp(double a, double b) => math.sqrt(a * a + b * b);

class Fighter {
  Fighter(this.side, this.def, this.attr, this.atlas) {
    x = side == 0 ? 4.5 : 13.5;
  }

  final int side; // 0 = kiri (pemain), 1 = kanan (AI)
  final CharacterDef def;
  final List<int> attr; // P S J C SP (current)
  final AtlasData atlas;

  double x = 0, y = 0, vx = 0, vy = 0;
  bool grounded = true;
  double lastAxis = 0;

  String anim = 'idle';
  double animT = 0;
  String? forced;

  double energy = 0;
  double rallyEnergy = 0;
  final Map<String, int> actionCounts = {};
  final MatchStats ms = MatchStats();

  ActionKind action = ActionKind.none;
  String actionAnim = 'idle';
  double actionT = 0;
  bool actionDone = false;
  bool isServe = false;
  double counterPressAt = -10;
  double counterArmUntil = -10;
  double coyoteT = 0;
  double stunT = 0;
  double receiveT = 0;
  bool ultArmed = false; // mode Ultimate aktif: sentuhan bola berikutnya = Ultimate

  double get facing => side == 0 ? 1.0 : -1.0;
  double get minX => side == 0 ? 0.45 : Tuning.netX + 0.55;
  double get maxX => side == 0 ? Tuning.netX - 0.55 : Tuning.courtW - 0.45;

  double get runSpeed =>
      Tuning.maxRunSpeed * clampD(0.80 + 0.20 * attr[1] / 100.0, 0.75, 1.15);
  double get kickPowerMul => clampD(0.75 + 0.25 * attr[0] / 100.0, 0.70, 1.25);
  double get jumpImpulse =>
      Tuning.baseJump * clampD(0.80 + 0.20 * attr[2] / 100.0, 0.75, 1.20);
  double get controlErr =>
      Tuning.baseControlError * clampD(1.20 - 0.20 * attr[3] / 100.0, 0.75, 1.20);
  double get controlMul => clampD(0.90 + 0.20 * attr[3] / 100.0, 0.90, 1.15);
  double get skillMul => clampD(0.70 + 0.30 * attr[4] / 100.0, 0.70, 1.25);

  double get chestX => x + facing * 0.05;
  double get chestY => y + 1.0;

  bool get ultimateReady => energy >= Tuning.energyMax - 0.001;
}

class _Contact {
  _Contact(this.type, this.priority, this.dist, this.reach);
  final int type; // 0 passive, 1 kick, 2 counter, 3 ultimate, 4 hand (fault)
  final int priority;
  final double dist;
  final double reach;
}

const List<List<double>> _sensors = [
  [0.28, 0.12, 0.16],
  [0.18, 0.55, 0.14],
  [0.05, 1.00, 0.20],
  [0.02, 1.25, 0.14],
  [0.06, 1.42, 0.14],
];

/// Sensor lengan (hanya aktif bila MatchConfig.handFault): [ox, oy, radius].
/// Berada di depan badan setinggi bahu-pinggang, di luar sensor dada/kaki.
const List<List<double>> _armSensors = [
  [0.48, 0.95, 0.12],
  [0.45, 1.20, 0.12],
];

// Pusat jangkauan tendangan per animasi: [ox, oy, radius].
const Map<String, List<double>> _kickReach = {
  'kick_low': [0.55, 0.30, 0.50],
  'kick_high': [0.45, 0.85, 0.55],
  'header': [0.15, 1.50, 0.50],
};

class _UltSpec {
  const _UltSpec(this.speed, this.depth, this.minDeg, this.maxDeg, this.curve);
  final double speed;
  final double depth;
  final double minDeg;
  final double maxDeg;
  final double curve;
}

const Map<String, _UltSpec> _ultSpecs = {
  'rush': _UltSpec(18.5, 6.5, -10, 25, 0),
  'sweep': _UltSpec(16.0, 5.5, -5, 20, 0),
  'precision': _UltSpec(15.5, 7.6, -10, 35, 0),
  'split': _UltSpec(14.0, 2.8, 40, 78, 0),
  'dive': _UltSpec(17.0, 2.2, -35, -5, 0),
  'spin': _UltSpec(15.5, 5.0, 0, 40, 5.0),
  'comet': _UltSpec(19.0, 4.0, -35, 10, 0),
};

class MatchSim {
  MatchSim({
    required this.left,
    required this.right,
    required this.cfg,
    required this.leftSrc,
    required this.rightSrc,
    int seed = 1,
  }) : rng = math.Random(seed) {
    fighters = [left, right];
    sources = [leftSrc, rightSrc];
    timeLeft = cfg.training ? 0 : cfg.durationSec.toDouble();
    server = rng.nextInt(2);
    phase = MatchPhase.ready;
  }

  final Fighter left;
  final Fighter right;
  final MatchConfig cfg;
  final IntentSource leftSrc;
  final IntentSource rightSrc;
  final math.Random rng;
  late final List<Fighter> fighters;
  late final List<IntentSource> sources;

  MatchPhase phase = MatchPhase.initializing;
  MatchPhase _prePause = MatchPhase.ready;
  double time = 0;
  double phaseT = 0;
  double timeLeft = 0;
  bool suddenDeath = false;
  bool pendingFinish = false;
  int winner = -2; // -2 belum, -1 seri, 0/1
  final List<int> scores = [0, 0];
  int server = 0;
  int lastScorer = -1;
  String lastPointReason = '';

  // Bola.
  double bx = 4.5, by = 1.9, bvx = 0, bvy = 0;
  bool ballHeld = true;
  double curveAcc = 0, curveT = 0;
  final List<int> touches = [0, 0];
  int lastTouchSide = -1;
  double lastContactTime = -10;
  int rallyCrosses = 0;
  bool serveStarted = false;
  double stuckT = 0;

  // Attack state & counter.
  int attackSide = -1;
  int counterRingFrame = -1;

  final List<SimEvent> events = [];

  List<SimEvent> drain() {
    final l = List<SimEvent>.from(events);
    events.clear();
    return l;
  }

  double get ballSpeed => _hyp(bvx, bvy);
  bool get isPlaying => phase == MatchPhase.serve || phase == MatchPhase.rally;

  void pause() {
    if (phase == MatchPhase.paused || phase == MatchPhase.finished) return;
    _prePause = phase;
    phase = MatchPhase.paused;
  }

  void resume() {
    if (phase == MatchPhase.paused) phase = _prePause;
  }

  double _gauss() =>
      (rng.nextDouble() + rng.nextDouble() + rng.nextDouble() - 1.5) * 2.0;

  /// Prediksi balistik sederhana (tanpa net/lantai) untuk AI & UI.
  List<double> predictBall(double t) => [
        bx + bvx * t,
        by + bvy * t - 0.5 * Tuning.gravity * t * t,
      ];

  // ---------------------------------------------------------------- step

  void step() {
    if (phase == MatchPhase.paused ||
        phase == MatchPhase.finished ||
        phase == MatchPhase.initializing) {
      return;
    }
    const dt = Tuning.dt;
    time += dt;
    phaseT += dt;

    switch (phase) {
      case MatchPhase.ready:
        if (phaseT >= Tuning.readyTime) _startServe();
        break;
      case MatchPhase.pointPause:
        if (phaseT >= Tuning.pointPauseTime) {
          if (pendingFinish) {
            _finish();
          } else {
            server = 1 - server;
            _startServe();
          }
        }
        break;
      default:
        break;
    }

    // Timer (tidak berjalan saat training).
    if (isPlaying && !cfg.training && !suddenDeath) {
      timeLeft -= dt;
      if (timeLeft <= 0) {
        timeLeft = 0;
        if (scores[0] != scores[1]) {
          _finish();
        } else {
          suddenDeath = true;
          events.add(SimEvent(EvKind.suddenDeath, -1, bx, by));
        }
      }
    }
    if (phase == MatchPhase.finished) return;

    // 1) input -> 2) intent -> karakter.
    for (var i = 0; i < 2; i++) {
      final f = fighters[i];
      final o = fighters[1 - i];
      Intent it;
      if (isPlaying) {
        it = sources[i].poll(this, f, o);
      } else {
        it = Intent();
      }
      _updateFighter(f, it, sources[i]);
    }

    // 3) bola.
    if (phase == MatchPhase.serve) {
      _holdBall();
    } else if (phase == MatchPhase.rally || phase == MatchPhase.pointPause) {
      _stepBall();
    }

    // 4) kontak -> attack state -> counter prompt -> aturan.
    if (phase == MatchPhase.rally) {
      _resolveContacts();
    }
    _updateAttackState();
    _updateCounterRing();
    if (phase == MatchPhase.rally) _checkRules();
  }

  // ---------------------------------------------------------------- serve

  void _startServe() {
    phase = MatchPhase.serve;
    phaseT = 0;
    serveStarted = false;
    ballHeld = true;
    touches[0] = 0;
    touches[1] = 0;
    lastTouchSide = -1;
    rallyCrosses = 0;
    attackSide = -1;
    stuckT = 0;
    curveT = 0;
    for (final f in fighters) {
      f.x = f.side == 0 ? 4.5 : 13.5;
      f.y = 0;
      f.vx = 0;
      f.vy = 0;
      f.grounded = true;
      f.action = ActionKind.none;
      f.actionDone = false;
      f.isServe = false;
      f.counterArmUntil = -10;
      f.stunT = 0;
      f.receiveT = 0;
      f.forced = null;
      f.rallyEnergy = 0;
      f.actionCounts.clear();
    }
    _holdBall();
    bvx = 0;
    bvy = 0;
  }

  void _holdBall() {
    final s = fighters[server];
    bx = s.x + s.facing * 0.55;
    by = 1.9;
    bvx = 0;
    bvy = 0;
  }

  void _launchServe(Fighter f) {
    final dir = f.facing;
    final vMax = Tuning.baseKickSpeed * f.kickPowerMul;
    final depth = 3.4 + rng.nextDouble() * 2.6;
    var tx = Tuning.netX + dir * depth + dir * _gauss() * f.controlErr * 0.35;
    tx = _clampTarget(tx, dir);
    final shot = solveShot(
      bx: bx,
      h: by - Tuning.ballR,
      dir: dir,
      targetX: tx,
      vDesired: vMax * 0.78,
      vMax: vMax,
    );
    bvx = shot.vx;
    bvy = shot.vy;
    ballHeld = false;
    phase = MatchPhase.rally;
    phaseT = 0;
    touches[f.side] = 1;
    lastTouchSide = f.side;
    lastContactTime = time;
    f.ms.legalTouches++;
    f.ms.kicks++;
    _gainEnergy(f, 2, key: 'touch');
    events.add(SimEvent(EvKind.serveHit, f.side, bx, by));
    events.add(SimEvent(EvKind.contact, f.side, bx, by, 'serve'));
  }

  double _clampTarget(double tx, double dir) {
    final lo = dir > 0 ? Tuning.netX + 1.2 : 0.8;
    final hi = dir > 0 ? Tuning.courtW - 0.8 : Tuning.netX - 1.2;
    return clampD(tx, lo, hi);
  }

  // ---------------------------------------------------------------- fighter

  void _updateFighter(Fighter f, Intent it, IntentSource src) {
    const dt = Tuning.dt;
    if (f.stunT > 0) f.stunT = math.max(0, f.stunT - dt);
    if (f.receiveT > 0) f.receiveT = math.max(0, f.receiveT - dt);

    // Aksi berjalan.
    if (f.action != ActionKind.none) {
      f.actionT += dt;
      final clip = f.atlas.clip(f.actionAnim);

      if (f.action == ActionKind.kick && f.isServe) {
        if (!f.actionDone && f.actionT >= clip.contactAt && phase == MatchPhase.serve) {
          f.actionDone = true;
          _launchServe(f);
        }
      }
      if (f.action == ActionKind.ultimate &&
          !f.actionDone &&
          f.actionT > clip.windowEnd) {
        f.actionDone = true;
        events.add(SimEvent(EvKind.ultimateWhiff, f.side, f.x, f.y));
      }
      if (f.actionT >= clip.total) {
        f.action = ActionKind.none;
        f.isServe = false;
        f.actionDone = false;
      }
    }
    if (f.action == ActionKind.counter && time > f.counterArmUntil) {
      // jendela habis tanpa kontak: tidak ada penalti tambahan (PRD §9.5).
      f.counterArmUntil = -10;
    }

    final canAct = isPlaying && f.stunT <= 0;

    // Ultimate = mode "armed": tekan sekali saat energi penuh; Ultimate otomatis
    // keluar pada sentuhan bola berikutnya selama bola belum menyentuh lantai.
    if (canAct && phase == MatchPhase.rally && it.ult) {
      src.consume('ult');
      if (!f.ultArmed && f.ultimateReady) {
        f.ultArmed = true;
        events.add(SimEvent(EvKind.ultimateArm, f.side, f.x, f.y));
      }
    }

    // Mulai aksi baru.
    if (canAct && f.action == ActionKind.none) {
      if (it.counter && _counterReady(f)) {
        src.consume('counter');
        f.action = ActionKind.counter;
        f.actionAnim = 'counter_good';
        f.actionT = 0;
        f.actionDone = false;
        f.counterPressAt = time;
        f.counterArmUntil = time + Tuning.counterWindow;
      } else if (it.kick) {
        if (phase == MatchPhase.serve) {
          if (f.side == server && !serveStarted) {
            src.consume('kick');
            serveStarted = true;
            f.action = ActionKind.kick;
            f.actionAnim = 'kick_high';
            f.actionT = 0;
            f.actionDone = false;
            f.isServe = true;
          }
        } else if (phase == MatchPhase.rally) {
          src.consume('kick');
          f.action = ActionKind.kick;
          f.actionT = 0;
          f.actionDone = false;
          f.isServe = false;
          f.actionAnim = _pickKick(f, it.kickType);
          f.ms.kicks++;
        }
      }
    }

    // Gerak horizontal.
    final locked = !canAct ||
        f.action == ActionKind.ultimate ||
        (f.action == ActionKind.kick && f.isServe);
    final axis = locked ? 0.0 : it.axis.clamp(-1.0, 1.0);
    if (!locked) f.lastAxis = axis;
    final targetVx = axis * f.runSpeed;
    final acc = f.grounded ? Tuning.groundAcc : Tuning.airAcc;
    final accUse = axis == 0 ? acc * 1.2 : acc;
    if (f.vx < targetVx) {
      f.vx = math.min(targetVx, f.vx + accUse * dt);
    } else if (f.vx > targetVx) {
      f.vx = math.max(targetVx, f.vx - accUse * dt);
    }

    // Lompat (coyote + buffer ada di sumber input).
    if (f.grounded) {
      f.coyoteT = Tuning.coyote;
    } else {
      f.coyoteT = math.max(0, f.coyoteT - dt);
    }
    if (canAct && !locked && it.jump && (f.grounded || f.coyoteT > 0)) {
      src.consume('jump');
      f.vy = f.jumpImpulse;
      f.grounded = false;
      f.coyoteT = 0;
      f.ms.jumps++;
      events.add(SimEvent(EvKind.jump, f.side, f.x, f.y));
    }

    // Integrasi.
    if (!f.grounded) {
      f.vy -= Tuning.playerGravity * dt;
      f.y += f.vy * dt;
      if (f.y <= 0) {
        f.y = 0;
        f.vy = 0;
        f.grounded = true;
        events.add(SimEvent(EvKind.landing, f.side, f.x, 0));
      }
    }
    f.x = clampD(f.x + f.vx * dt, f.minX, f.maxX);
    if (f.x <= f.minX && f.vx < 0) f.vx = 0;
    if (f.x >= f.maxX && f.vx > 0) f.vx = 0;

    _updateAnim(f);
  }

  String _pickKick(Fighter f, int forced) {
    if (forced == 1) return 'kick_low';
    if (forced == 2) return 'kick_high';
    if (forced == 3) return 'header';
    final rel = by - f.y;
    if (rel < 0.75) return 'kick_low';
    if (rel < 1.5) return 'kick_high';
    return 'header';
  }

  void _updateAnim(Fighter f) {
    String name;
    if (f.forced != null) {
      name = f.forced!;
    } else if (f.action != ActionKind.none) {
      name = f.actionAnim;
    } else if (f.receiveT > 0) {
      name = 'receive';
    } else if (!f.grounded) {
      name = 'jump';
    } else if (f.vx.abs() > 0.4) {
      name = 'run';
    } else {
      name = 'idle';
    }
    if (f.action != ActionKind.none && f.forced == null) {
      f.anim = name;
      f.animT = f.actionT;
      return;
    }
    if (name != f.anim) {
      f.anim = name;
      f.animT = 0;
    } else {
      f.animT += Tuning.dt;
    }
  }

  // ---------------------------------------------------------------- ball

  void _stepBall() {
    const dt = Tuning.dt;
    final px = bx;
    final py = by;
    bvy -= Tuning.gravity * dt;
    if (curveT > 0) {
      bvx += curveAcc * dt;
      curveT -= dt;
    }
    final damp = 1.0 - Tuning.ballDamp * dt;
    bvx *= damp;
    bvy *= damp;
    final sp = ballSpeed;
    if (sp > Tuning.ballMaxSpeed) {
      final k = Tuning.ballMaxSpeed / sp;
      bvx *= k;
      bvy *= k;
    }
    bx += bvx * dt;
    by += bvy * dt;

    if (phase == MatchPhase.rally) {
      _netCollision(px, py);
    } else {
      // pointPause: bola menggelinding di dalam batas lebar.
      if (bx < -3 || bx > Tuning.courtW + 3) {
        bvx = -bvx * 0.5;
        bx = clampD(bx, -3, Tuning.courtW + 3);
      }
    }

    if (by <= Tuning.ballR) {
      by = Tuning.ballR;
      if (phase == MatchPhase.rally) _onFloor();
      if (bvy < 0) {
        bvy = -bvy * Tuning.ballRest;
        if (bvy < 0.6) bvy = 0;
        bvx *= 0.85;
      }
      if (bvy == 0) bvx *= 0.97;
    }
  }

  void _netCollision(double px, double py) {
    final d0 = px - Tuning.netX;
    final d1 = bx - Tuning.netX;
    final crossed = (d0 < 0 && d1 >= 0) || (d0 > 0 && d1 <= 0);
    if (crossed && bx != px) {
      final f = (Tuning.netX - px) / (bx - px);
      final yc = py + (by - py) * f;
      if (yc - Tuning.ballR < Tuning.netH - 0.05) {
        final from = d0 < 0 ? -1.0 : 1.0;
        bx = Tuning.netX + from * (Tuning.ballR + Tuning.netHalfW + 0.01);
        bvx = from * math.max(0.8, bvx.abs() * 0.30);
        bvy *= 0.7;
        events.add(SimEvent(EvKind.netHit, -1, bx, by));
      } else {
        _onCrossNet(d1 > 0 ? 1 : 0);
      }
    } else {
      // Bola lambat yang berada di dalam badan net.
      final inside = (bx - Tuning.netX).abs() < Tuning.ballR + Tuning.netHalfW &&
          by - Tuning.ballR < Tuning.netH - 0.05;
      if (inside) {
        final from = bx < Tuning.netX ? -1.0 : 1.0;
        bx = Tuning.netX + from * (Tuning.ballR + Tuning.netHalfW + 0.01);
        bvx = from * math.max(0.8, bvx.abs() * 0.3);
      }
    }

    // Watchdog bola tersangkut dekat net (PRD §12.9).
    if ((bx - Tuning.netX).abs() < 0.3 &&
        ballSpeed < 0.8 &&
        by > Tuning.ballR + 0.05) {
      stuckT += Tuning.dt;
      if (stuckT > 0.6) {
        final side = lastTouchSide == 1 ? 1.0 : -1.0;
        bvx = side * 1.5;
        bvy = 3.0;
        stuckT = 0;
        events.add(SimEvent(EvKind.recovery, -1, bx, by));
      }
    } else {
      stuckT = 0;
    }
  }

  void _onCrossNet(int toSide) {
    touches[toSide] = 0;
    rallyCrosses++;
    final hitter = 1 - toSide;
    if (lastTouchSide == hitter) {
      _gainEnergy(fighters[hitter], 4, key: 'cross');
    }
    for (final f in fighters) {
      if (rallyCrosses > f.ms.longestRally) f.ms.longestRally = rallyCrosses;
    }
    events.add(SimEvent(EvKind.crossNet, toSide, bx, by));
  }

  void _onFloor() {
    final inBounds = bx >= 0 && bx <= Tuning.courtW;
    if (!inBounds) {
      // Bola keluar setelah sentuhan terakhir.
      final loser = lastTouchSide < 0 ? server : lastTouchSide;
      _awardPoint(1 - loser, 'out');
      return;
    }
    final landedSide = bx < Tuning.netX ? 0 : 1;
    _awardPoint(1 - landedSide, 'floor');
  }

  void _checkRules() {
    if (bx < -Tuning.wallOut || bx > Tuning.courtW + Tuning.wallOut) {
      final loser = lastTouchSide < 0 ? server : lastTouchSide;
      _awardPoint(1 - loser, 'out');
    }
  }

  // ---------------------------------------------------------------- contact

  double _dist(double ax, double ay) => _hyp(bx - ax, by - ay);

  _Contact? _tryContact(Fighter f) {
    final onOwnSide = (bx - Tuning.netX) * f.facing <= 0.25;
    if (!onOwnSide) return null;
    _Contact? best;

    // Counter (aktif saat armed).
    if (f.counterArmUntil > time) {
      final d = _dist(f.chestX, f.chestY);
      if (d <= Tuning.counterReach) {
        best = _Contact(2, 3, d, Tuning.counterReach);
      }
    }

    // Ultimate.
    if (best == null &&
        f.action == ActionKind.ultimate &&
        !f.actionDone) {
      final clip = f.atlas.clip('ultimate');
      if (f.actionT >= clip.windowStart - 0.02 && f.actionT <= clip.windowEnd) {
        final d = _dist(f.x + f.facing * 0.4, f.y + 0.9);
        if (d <= 2.3) best = _Contact(3, 3, d, 2.3);
      }
    }

    // Tendangan.
    if (best == null &&
        f.action == ActionKind.kick &&
        !f.isServe &&
        !f.actionDone) {
      final clip = f.atlas.clip(f.actionAnim);
      final kr = _kickReach[f.actionAnim];
      if (kr != null &&
          f.actionT >= clip.windowStart - 0.02 &&
          f.actionT <= clip.windowEnd) {
        final assist = Tuning.reachAssist + 0.2 * (f.attr[3] / 100.0);
        final reach = kr[2] + Tuning.ballR + assist;
        final d = _dist(f.x + f.facing * kr[0], f.y + kr[1]);
        if (d <= reach) {
          best = _Contact(1, 3, d, reach);
        } else if (f.actionT >= clip.contactAt && d <= reach * 1.5) {
          best = _Contact(1, 3, d, reach * 1.5);
        }
      }
    }

    // Pasif: sensor tubuh.
    if (best == null) {
      var bd = double.infinity;
      var br = 1.0;
      for (final s in _sensors) {
        final reach = s[2] + Tuning.ballR;
        final d = _dist(f.x + f.facing * s[0], f.y + s[1]);
        if (d <= reach && d < bd) {
          bd = d;
          br = reach;
        }
      }
      if (bd.isFinite) best = _Contact(0, 1, bd, br);

      // Hand fault: lengan kena bola lebih dulu daripada sensor tubuh yang sah,
      // saat pemain tidak sedang melakukan aksi (kick/ult/counter).
      if (cfg.handFault && f.action == ActionKind.none && !f.ultArmed) {
        for (final a in _armSensors) {
          final reach = a[2] + Tuning.ballR;
          final d = _dist(f.x + f.facing * a[0], f.y + a[1]);
          if (d <= reach && (!bd.isFinite || d < bd * 0.8)) {
            return _Contact(4, 2, d, reach);
          }
        }
      }
    }
    // Ultimate armed: kontak apa pun (badan/tendangan) diubah jadi Ultimate,
    // dengan jangkauan tambahan agar mudah kena.
    if (f.ultArmed && phase == MatchPhase.rally && f.ultimateReady) {
      if (best == null) {
        final d = _dist(f.chestX, f.chestY);
        const r = 1.0 + Tuning.ballR;
        if (d <= r) best = _Contact(3, 2, d, r);
      } else if (best.type == 0 || best.type == 1) {
        best = _Contact(3, best.priority, best.dist, best.reach);
      }
    }
    return best;
  }

  void _resolveContacts() {
    if (time - lastContactTime < Tuning.contactCooldown) return;
    Fighter? bf;
    _Contact? bc;
    for (final f in fighters) {
      final c = _tryContact(f);
      if (c == null) continue;
      if (bc == null ||
          c.priority > bc.priority ||
          (c.priority == bc.priority && c.dist < bc.dist)) {
        bf = f;
        bc = c;
      }
    }
    if (bf != null && bc != null) _applyContact(bf, bc);
  }

  void _applyContact(Fighter f, _Contact c) {
    final side = f.side;
    if (c.type == 4) {
      lastContactTime = time;
      f.ms.faults++;
      events.add(SimEvent(EvKind.fault, side, bx, by, 'hand'));
      _awardPoint(1 - side, 'hand');
      return;
    }
    final newTouch = touches[side] + 1;
    if (newTouch > 3) {
      f.ms.faults++;
      events.add(SimEvent(EvKind.fault, side, bx, by, 'touch'));
      _awardPoint(1 - side, 'touches');
      return;
    }
    if (c.type == 3 && f.ultArmed) {
      f.ultArmed = false;
      f.energy = 0;
      f.ms.ultimates++;
      f.action = ActionKind.ultimate;
      f.actionAnim = 'ultimate';
      f.actionT = f.atlas.clip('ultimate').contactAt;
      f.actionDone = true;
      events.add(SimEvent(EvKind.ultimateStart, f.side, f.x, f.y));
    }
    final incoming = ballSpeed;
    final wasAttack = attackSide == side;
    touches[side] = newTouch;
    lastTouchSide = side;
    lastContactTime = time;
    f.ms.legalTouches++;
    if (f.y > 0.3) f.ms.aerialContacts++;
    final q = c.reach <= 0 ? 1.0 : c.dist / c.reach;
    final quality = q < 0.35 ? 1.30 : (q < 0.7 ? 1.15 : 1.0);
    _gainEnergy(f, 2, key: 'touch', q: quality);

    var type = c.type;
    var counterClass = 0; // 1 good, 2 perfect
    if (type == 2) {
      final lead = f.atlas.clip('counter_good').contactAt;
      final diff = ((time - f.counterPressAt) - lead).abs();
      if (diff <= Tuning.perfectWindow) {
        counterClass = 2;
      } else if (diff <= Tuning.goodWindow) {
        counterClass = 1;
      } else {
        type = 0; // miss -> kontak normal
      }
      f.counterArmUntil = -10;
    }

    if (type == 0) {
      _passiveReturn(f, incoming, wasAttack);
    } else if (type == 1) {
      _kickReturn(f, q);
    } else if (type == 2) {
      _counterReturn(f, incoming, counterClass);
    } else {
      _ultimateReturn(f);
    }
    f.actionDone = true;
    events.add(SimEvent(EvKind.contact, side, bx, by,
        type == 0 ? 'passive' : (type == 1 ? 'kick' : (type == 2 ? 'counter' : 'ult'))));
  }

  void _passiveReturn(Fighter f, double incoming, bool wasAttack) {
    final dir = f.facing;
    final noise = _gauss() * f.controlErr * 0.35;
    final tx = clampD(f.x + dir * 1.5 + noise, f.minX, f.maxX);
    const apex = 2.7;
    final h0 = by;
    final vy0 = math.sqrt(2.0 * Tuning.gravity * math.max(0.8, apex - h0));
    final disc = vy0 * vy0 + 2.0 * Tuning.gravity * (h0 - 1.1);
    final t = (vy0 + math.sqrt(math.max(0.01, disc))) / Tuning.gravity;
    bvx = clampD((tx - bx) / t, -4.5, 4.5);
    bvy = vy0;
    f.ms.receives++;
    if (incoming > 2.0) _gainEnergy(f, 3, key: 'receive');
    if (wasAttack) _gainEnergy(f, 3, key: 'block');
    if (f.action == ActionKind.none) f.receiveT = f.atlas.clip('receive').total;
  }

  void _kickReturn(Fighter f, double q) {
    final dir = f.facing;
    final anim = f.actionAnim;
    final h = by - Tuning.ballR;
    var depth = 4.5;
    final fwd = f.lastAxis * dir;
    if (fwd > 0.4) {
      depth += 2.2;
    } else if (fwd < -0.4) {
      depth -= 2.8;
    }
    var vMax = Tuning.baseKickSpeed * f.kickPowerMul;
    var vDes = vMax * (anim == 'kick_low' ? 0.72 : (anim == 'header' ? 0.92 : 0.84));
    if (anim == 'header' && h > 1.7) {
      depth = 2.3 + (fwd > 0.4 ? 1.6 : 0.0);
      vDes = vMax * 0.95;
    }
    vMax *= anim == 'header' ? 0.97 : 1.0;
    var tx = Tuning.netX + dir * depth + dir * _gauss() * f.controlErr * 0.5;
    tx = _clampTarget(tx, dir);
    final shot = solveShot(
        bx: bx, h: h, dir: dir, targetX: tx, vDesired: vDes, vMax: vMax);
    bvx = shot.vx;
    bvy = shot.vy;
  }

  void _counterReturn(Fighter f, double incoming, int cls) {
    final dir = f.facing;
    final h = by - Tuning.ballR;
    double vOut;
    double depth;
    if (cls == 2) {
      vOut = math.min(incoming * 1.10 * f.skillMul, 20.0);
      depth = 5.0;
      f.actionAnim = 'counter_perfect';
      f.actionT = f.atlas.clip('counter_perfect').contactAt;
      f.ms.perfectCounters++;
      _gainEnergy(f, 14, key: 'counter');
      events.add(SimEvent(EvKind.counterPerfect, f.side, bx, by));
    } else {
      vOut = math.max(incoming * 0.75 * f.controlMul, 9.0);
      depth = 4.2;
      f.actionT = f.atlas.clip('counter_good').contactAt;
      f.ms.goodCounters++;
      _gainEnergy(f, 8, key: 'counter');
      events.add(SimEvent(EvKind.counterGood, f.side, bx, by));
    }
    vOut = math.min(vOut, 20.0);
    var tx = Tuning.netX + dir * depth + dir * _gauss() * f.controlErr * 0.3;
    tx = _clampTarget(tx, dir);
    final shot = solveShot(
        bx: bx, h: h, dir: dir, targetX: tx, vDesired: vOut, vMax: 20.5);
    bvx = shot.vx;
    bvy = shot.vy;
  }

  void _ultimateReturn(Fighter f) {
    final dir = f.facing;
    final h = by - Tuning.ballR;
    final spec = _ultSpecs[f.def.ultimateStyle] ?? _ultSpecs['rush']!;
    final vDes = math.min(spec.speed * f.skillMul, 20.5);
    var tx = Tuning.netX + dir * spec.depth + dir * _gauss() * f.controlErr * 0.3;
    tx = _clampTarget(tx, dir);
    final shot = solveShot(
      bx: bx,
      h: h,
      dir: dir,
      targetX: tx,
      vDesired: vDes,
      vMax: math.min(21.0, vDes * 1.25),
      minDeg: spec.minDeg,
      maxDeg: spec.maxDeg,
    );
    bvx = shot.vx;
    bvy = shot.vy;
    if (spec.curve != 0) {
      curveAcc = spec.curve * (rng.nextBool() ? 1.0 : -1.0);
      curveT = 0.5;
    }
    events.add(SimEvent(EvKind.ultimateHit, f.side, bx, by, f.def.ultimateStyle));
  }

  // ---------------------------------------------------------------- energy

  void _gainEnergy(Fighter f, double base, {String key = '', double q = 1.0}) {
    var dim = 1.0;
    if (key.isNotEmpty) {
      final n = f.actionCounts[key] ?? 0;
      dim = n == 0 ? 1.0 : (n == 1 ? 0.75 : 0.5);
      f.actionCounts[key] = n + 1;
    }
    var gain = base * q * dim;
    final room = Tuning.rallyEnergyCap - f.rallyEnergy;
    if (gain > room) gain = room;
    if (gain <= 0) return;
    f.rallyEnergy += gain;
    final was = f.energy;
    f.energy = math.min(Tuning.energyMax, f.energy + gain);
    if (was < Tuning.energyMax && f.energy >= Tuning.energyMax - 0.001) {
      f.ms.energyFilled = true;
      events.add(SimEvent(EvKind.energyFull, f.side, f.x, f.y));
    }
  }

  /// Hanya untuk mode Training.
  void debugFillEnergy(int side) {
    final f = fighters[side];
    f.energy = Tuning.energyMax;
    f.ms.energyFilled = true;
  }

  // ---------------------------------------------------------------- attack/counter

  void _updateAttackState() {
    attackSide = -1;
    if (phase != MatchPhase.rally || ballHeld) return;
    if (ballSpeed < Tuning.attackSpeed) return;
    if (by < 0.25) return;
    final s = bvx < 0 ? 0 : 1;
    if (lastTouchSide == s) return;
    attackSide = s;
  }

  bool _counterReady(Fighter f) {
    if (attackSide != f.side) return false;
    return _dist(f.chestX, f.chestY) <= Tuning.counterRange;
  }

  bool counterReady(Fighter f) => _counterReady(f);

  /// Perkiraan waktu hingga bola masuk jangkauan counter (detik) atau null.
  double? timeToReach(Fighter f, double reach) {
    var x = bx;
    var y = by;
    var vx = bvx;
    var vy = bvy;
    const dt = Tuning.dt;
    for (var i = 0; i < 60; i++) {
      vy -= Tuning.gravity * dt;
      x += vx * dt;
      y += vy * dt;
      if (y < Tuning.ballR) return null;
      if (_hyp(x - f.chestX, y - f.chestY) <= reach) return (i + 1) * dt;
    }
    return null;
  }

  void _updateCounterRing() {
    counterRingFrame = -1;
    final p = left; // HUD hanya untuk pemain.
    if (phase != MatchPhase.rally || !_counterReady(p)) return;
    if (p.action != ActionKind.none) return;
    final tc = timeToReach(p, Tuning.counterReach);
    if (tc == null) return;
    final lead = p.atlas.clip('counter_good').contactAt;
    final rem = tc - lead;
    if (rem > Tuning.counterWindow) return;
    final prog = 1.0 - clampD(rem / Tuning.counterWindow, 0.0, 1.0);
    counterRingFrame = (prog * 11).floor().clamp(0, 11);
  }

  // ---------------------------------------------------------------- points

  void _awardPoint(int scorer, String reason) {
    if (phase != MatchPhase.rally && phase != MatchPhase.serve) return;
    for (final x in fighters) {
      x.ultArmed = false;
    }
    scores[scorer]++;
    lastScorer = scorer;
    lastPointReason = reason;
    final sf = fighters[scorer];
    sf.ms.points++;
    sf.energy = math.min(Tuning.energyMax, sf.energy + 8);
    if (sf.energy >= Tuning.energyMax - 0.001) sf.ms.energyFilled = true;
    phase = MatchPhase.pointPause;
    phaseT = 0;
    attackSide = -1;
    ballHeld = false;
    for (final f in fighters) {
      f.action = ActionKind.none;
      f.counterArmUntil = -10;
      f.forced = f.side == scorer ? 'point_won' : 'point_lost';
      f.anim = f.forced!;
      f.animT = 0;
    }
    events.add(SimEvent(EvKind.point, scorer, bx, by, reason));
    if (suddenDeath ||
        (cfg.targetPoints > 0 && scores[scorer] >= cfg.targetPoints)) {
      pendingFinish = true;
    }
  }

  void _finish() {
    if (phase == MatchPhase.finished) return;
    phase = MatchPhase.finished;
    if (scores[0] > scores[1]) {
      winner = 0;
    } else if (scores[1] > scores[0]) {
      winner = 1;
    } else {
      winner = -1;
    }
    for (final f in fighters) {
      f.action = ActionKind.none;
      f.forced = winner == -1 ? 'idle' : (winner == f.side ? 'win' : 'lose');
      f.anim = f.forced!;
      f.animT = 0;
    }
    events.add(SimEvent(EvKind.matchEnd, winner, bx, by));
  }

  /// Dipanggil game untuk menganimasikan karakter pada layar hasil.
  void tickCosmetics() {
    for (final f in fighters) {
      f.animT += Tuning.dt;
    }
  }
}
