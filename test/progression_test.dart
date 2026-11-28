import 'package:flutter_test/flutter_test.dart';
import 'package:takraball/data/progression.dart';
import 'package:takraball/data/save_data.dart';

void main() {
  test('event seed deterministik dan berbeda antar minggu', () {
    expect(eventSeed(2026, 48, 1), eventSeed(2026, 48, 1));
    expect(eventSeed(2026, 48, 1) != eventSeed(2026, 49, 1), true);
  });

  test('event window Senin 00:00 - Minggu 23:59', () {
    final e = EventDef.forDate(DateTime(2026, 11, 28, 12)); // Sabtu
    final s = DateTime.fromMillisecondsSinceEpoch(e.startMs);
    final en = DateTime.fromMillisecondsSinceEpoch(e.endMs);
    expect(s.weekday, DateTime.monday);
    expect([s.hour, s.minute], [0, 0]);
    expect(en.weekday, DateTime.sunday);
    expect([en.hour, en.minute], [23, 59]);
    expect(e.id, 'ev_2026_w48_v1');
  });

  test('minggu yang sama -> event sama', () {
    final a = EventDef.forDate(DateTime(2026, 11, 23, 0, 1));
    final b = EventDef.forDate(DateTime(2026, 11, 29, 23, 0));
    expect(a.id, b.id);
    expect(a.seed, b.seed);
  });

  test('poin event: training 0, cap 120, tidak negatif', () {
    final e = EventDef.forDate(DateTime(2026, 11, 28));
    const t = EventMatch(
        mode: 'training', charId: 'raka', won: true, scoreFor: 9,
        counters: 9, ultimates: 9, wave: 1);
    expect(e.pointsFor(t), 0);
    const big = EventMatch(
        mode: 'endless', charId: 'raka', won: true, scoreFor: 20,
        counters: 50, ultimates: 50, wave: 50);
    expect(e.pointsFor(big) <= 120, true);
    expect(e.pointsFor(big) >= 0, true);
  });

  test('mastery berurutan dan claim satu level per kali', () {
    final m = MasteryProgress();
    m.add('touches', 50); // level 2 tanpa level 1 -> belum ada level
    expect(m.reached, 0);
    m.add('matches', 3);
    expect(m.reached, 2);
    expect(m.canClaim, true);
  });

  test('save v1 lama termigrasi tanpa kehilangan progress', () {
    final old = {
      'schema': 1,
      'coins': 777,
      'owned': ['raka', 'aiman', 'minh'],
    };
    final d = SaveData.fromJson(old);
    expect(d.coins, 777);
    expect(d.owned.contains('minh'), true);
    expect(d.events, isEmpty);
    expect(d.cosmeticTokens, 0);
  });

  test('save roundtrip menyimpan event, mastery, inventory', () {
    final d = SaveData();
    final e = EventDef.forDate(DateTime(2026, 11, 28));
    d.events[e.id] = EventProgress(
        id: e.id, seed: e.seed, startMs: e.startMs, endMs: e.endMs, points: 120)
      ..claimed.add(0);
    d.mastery['raka'] = MasteryProgress(counts: {'matches': 4}, claimed: 1);
    d.inventory.add('flag_ID');
    d.totals['wins'] = 3;
    final r = SaveData.fromJson(d.toJson());
    expect(r.events[e.id]!.points, 120);
    expect(r.events[e.id]!.claimed, {0});
    expect(r.events[e.id]!.seed, e.seed);
    expect(r.mastery['raka']!.claimed, 1);
    expect(r.inventory, {'flag_ID'});
    expect(r.totals['wins'], 3);
  });

  test('save roundtrip: league, kontrol, vfx, telemetri', () {
    final d = SaveData()
      ..controlStyle = 'joystick'
      ..lowVfx = true
      ..leagueDivision = 2
      ..telemetry['app_launch'] = 4;
    final r = SaveData.fromJson(d.toJson());
    expect(r.controlStyle, 'joystick');
    expect(r.lowVfx, true);
    expect(r.leagueDivision, 2);
    expect(r.telemetry['app_launch'], 4);
    expect(r.league, isNull);
  });
}
