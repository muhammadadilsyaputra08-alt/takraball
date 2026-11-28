import 'package:flutter_test/flutter_test.dart';
import 'package:takraball/data/cup.dart';

void main() {
  const pool = ['raka', 'aiman', 'niran', 'minh', 'tala', 'jiawei', 'haziq', 'kham'];

  test('bracket berisi pemain, tanpa duplikat', () {
    final c = CupState.create(size: 8, playerId: 'raka', pool: pool, seed: 5);
    expect(c.alive.length, 8);
    expect(c.alive.toSet().length, 8);
    expect(c.alive.contains('raka'), true);
    expect(c.alive.contains(c.opponentId), true);
  });

  test('juara setelah menang semua babak, deterministik', () {
    CupState run() {
      final c = CupState.create(size: 8, playerId: 'raka', pool: pool, seed: 9);
      while (c.active) {
        c.report(playerWon: true, rating: {});
      }
      return c;
    }

    final a = run(), b = run();
    expect(a.status, 'champion');
    expect(a.history.map((e) => e.join()).toList(),
        b.history.map((e) => e.join()).toList());
    expect(a.history.length, 3);
  });

  test('kalah = gugur dan roundtrip json', () {
    final c = CupState.create(size: 4, playerId: 'raka', pool: pool, seed: 2);
    c.report(playerWon: false, rating: {});
    expect(c.status, 'eliminated');
    final r = CupState.fromJson(c.toJson());
    expect(r.status, 'eliminated');
    expect(r.alive, c.alive);
  });
}
