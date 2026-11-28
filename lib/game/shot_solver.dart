import 'dart:math' as math;

import '../config/tuning.dart';

class Shot {
  const Shot(this.vx, this.vy, this.ok);
  final double vx;
  final double vy;
  final bool ok;
  double get speed => math.sqrt(vx * vx + vy * vy);
}

/// Menghitung kecepatan awal bola agar mendarat di [targetX] (lantai) dan
/// melewati net dengan margin. Ini "arcade assist": hasil akhir tetap
/// ditentukan fisika bola (gravitasi + net), bukan teleport.
///
/// [h] = tinggi bola dari lantai (pusat bola - radius).
/// [dir] = +1 menembak ke kanan, -1 ke kiri.
Shot solveShot({
  required double bx,
  required double h,
  required double dir,
  required double targetX,
  required double vDesired,
  required double vMax,
  double minDeg = -35,
  double maxDeg = 78,
  double netMargin = 0.35,
  double lowBias = 0.0,
}) {
  const g = Tuning.gravity;
  var dx = (targetX - bx) * dir;
  if (dx < 0.6) dx = 0.6;
  final netDx = (Tuning.netX - bx) * dir;
  final mustCrossNet = netDx > 0.05;

  double bestScore = double.infinity;
  double bestV = 0;
  double bestTh = 0;
  var found = false;

  for (var deg = minDeg.round(); deg <= maxDeg.round(); deg++) {
    final th = deg * math.pi / 180.0;
    final c = math.cos(th);
    final t = math.tan(th);
    final denom = 2.0 * c * c * (h + dx * t);
    if (denom <= 0.02) continue;
    final v = math.sqrt(g * dx * dx / denom);
    if (v > vMax || v < 2.0) continue;
    if (mustCrossNet) {
      final yNet = h + netDx * t - g * netDx * netDx / (2.0 * v * v * c * c);
      if (yNet < Tuning.netH + netMargin) continue;
    }
    final score = (v - vDesired).abs() + lowBias * deg.abs() * 0.02;
    if (score < bestScore) {
      bestScore = score;
      bestV = v;
      bestTh = th;
      found = true;
    }
  }

  if (!found) {
    // Fallback: lob tinggi, kecepatan dibatasi.
    final th = 68.0 * math.pi / 180.0;
    final c = math.cos(th);
    final t = math.tan(th);
    final denom = 2.0 * c * c * (h + dx * t);
    var v = denom > 0.02 ? math.sqrt(g * dx * dx / denom) : vMax;
    v = math.min(v, vMax);
    return Shot(dir * v * c, v * math.sin(th), false);
  }
  return Shot(dir * bestV * math.cos(bestTh), bestV * math.sin(bestTh), true);
}
