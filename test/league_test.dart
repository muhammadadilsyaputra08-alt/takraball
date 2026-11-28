import 'package:flutter_test/flutter_test.dart';
import 'package:takraball/data/league.dart';

void main() {
  const pool = ['raka', 'aiman', 'niran', 'minh', 'tala', 'jiawei', 'haziq'];

  test('jadwal round-robin: pemain bertemu 5 lawan berbeda', () {
    final l = LeagueState.create(division: 4, playerId: 'raka', pool: pool, seed: 3);
    final opps = <String>{};
    for (var r = 0; r < 5; r++) {
      l.round = r;
      opps.add(l.opponentId);
      final seen = <int>{};
      for (final p in l.pairings(r)) {
        seen..add(p[0])..add(p[1]);
      }
      expect(seen.length, 6);
    }
    expect(opps.length, 5);
  });

  test('menang semua -> posisi 1 dan promosi', () {
    final l = LeagueState.create(division: 3, playerId: 'raka', pool: pool, seed: 4);
    while (l.active) {
      l.report(playerWon: true, rating: {});
    }
    expect(l.lastPosition, 1);
    expect(l.lastOutcome, 'promoted');
    expect(l.nextDivision, 2);
  });

  test('kalah semua di divisi 4 -> tetap (tidak turun lagi)', () {
    final l = LeagueState.create(division: 4, playerId: 'raka', pool: pool, seed: 6);
    while (l.active) {
      l.report(playerWon: false, rating: {});
    }
    expect(l.lastOutcome, 'stayed');
    expect(LeagueState.fromJson(l.toJson()).lastPosition, l.lastPosition);
  });
}
