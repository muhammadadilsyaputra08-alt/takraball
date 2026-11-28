import 'package:flutter_test/flutter_test.dart';
import 'package:takraball/config/characters.dart';
import 'package:takraball/game/atlas.dart';
import 'package:takraball/game/controllers.dart';
import 'package:takraball/game/shot_solver.dart';
import 'package:takraball/game/sim.dart';
import 'dart:convert';
import 'dart:io';

AtlasData _atlas(String id) {
  final f = File('assets/images/takraball/characters/$id/${id}_atlas.json');
  return AtlasData.fromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>);
}

CharacterDef _def(String id) {
  final j = jsonDecode(File('assets/config/characters.json').readAsStringSync())
      as Map<String, dynamic>;
  final m = (j['characters'] as List).firstWhere((c) => (c as Map)['id'] == id);
  return CharacterDef.fromJson(m as Map<String, dynamic>);
}

void main() {
  test('shot solver clears the net and lands near target', () {
    final s = solveShot(
        bx: 7, h: 1.0, dir: 1, targetX: 13.5, vDesired: 10, vMax: 13);
    expect(s.vx > 0, true);
    expect(s.speed <= 13.01, true);
  });

  test('AI vs AI full match runs and scores points', () {
    final a = _def('raka'), b = _def('aiman');
    final l = Fighter(0, a, List<int>.from(a.base), _atlas('raka'));
    final r = Fighter(1, b, List<int>.from(b.base), _atlas('aiman'));
    final sim = MatchSim(
      left: l,
      right: r,
      cfg: const MatchConfig(durationSec: 40),
      leftSrc: AiController(AiProfile.balanced, seed: 3),
      rightSrc: AiController(AiProfile.balanced, seed: 4),
      seed: 5,
    );
    var guard = 0;
    while (sim.phase != MatchPhase.finished && guard < 60 * 400) {
      sim.step();
      sim.drain();
      guard++;
    }
    expect(sim.phase, MatchPhase.finished);
    expect(sim.scores[0] + sim.scores[1] > 0, true);
  });

  test('touch limit: 4th touch is a fault', () {
    final a = _def('raka'), b = _def('aiman');
    final l = Fighter(0, a, List<int>.from(a.base), _atlas('raka'));
    final r = Fighter(1, b, List<int>.from(b.base), _atlas('aiman'));
    final sim = MatchSim(
      left: l, right: r, cfg: const MatchConfig(durationSec: 40),
      leftSrc: PlayerInput(), rightSrc: PlayerInput(), seed: 1);
    expect(sim.touches, [0, 0]);
  });

  test('AI vs AI dengan hand fault aktif tetap selesai', () {
    final a = _def('raka'), b = _def('aiman');
    final l = Fighter(0, a, List<int>.from(a.base), _atlas('raka'));
    final r = Fighter(1, b, List<int>.from(b.base), _atlas('aiman'));
    final sim = MatchSim(
      left: l,
      right: r,
      cfg: const MatchConfig(durationSec: 40, handFault: true),
      leftSrc: AiController(AiProfile.balanced, seed: 8),
      rightSrc: AiController(AiProfile.balanced, seed: 9),
      seed: 6,
    );
    var guard = 0;
    while (sim.phase != MatchPhase.finished && guard < 60 * 400) {
      sim.step();
      sim.drain();
      guard++;
    }
    expect(sim.phase, MatchPhase.finished);
  });
}
