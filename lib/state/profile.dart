import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/audio_service.dart';
import '../config/characters.dart';
import '../data/cup.dart';
import '../data/league.dart';
import '../data/progression.dart';
import '../data/save_data.dart';
import '../game/sim.dart';

final rosterProvider = FutureProvider<Roster>((ref) => Roster.load());

final profileProvider = StateNotifierProvider<ProfileNotifier, SaveData>(
    (ref) => ProfileNotifier(SaveRepository()));

class MatchRecord {
  MatchRecord({
    required this.mode,
    required this.charId,
    required this.oppId,
    required this.scoreFor,
    required this.scoreAgainst,
    required this.won,
    required this.stats,
    this.wave = 0,
  });
  final String mode; // training | endless | match
  final String charId;
  final String oppId;
  final int scoreFor;
  final int scoreAgainst;
  final bool won;
  final MatchStats stats;
  final int wave;
}

class MatchReward {
  MatchReward(this.coins, this.completed, {this.eventPoints = 0});
  final int coins;
  final int eventPoints;
  final List<String> completed; // judul misi yang selesai
}

String _dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _weekKey(DateTime d) {
  final monday = d.subtract(Duration(days: d.weekday - 1));
  return _dayKey(monday);
}

class ProfileNotifier extends StateNotifier<SaveData> {
  ProfileNotifier(this._repo) : super(SaveData());
  final SaveRepository _repo;
  bool loaded = false;

  /// Analitik LOKAL saja (tidak dikirim ke mana pun), PRD §23.
  void _ev(SaveData d, String name, [int n = 1]) {
    if (n > 0) d.telemetry[name] = (d.telemetry[name] ?? 0) + n;
  }

  Future<void> logEvent(String name) async {
    final d = state.copy();
    _ev(d, name);
    await _commit(d);
  }

  Future<void> load() async {
    final d = await _repo.load();
    _ev(d, 'app_launch');
    final now = DateTime.now();
    _rollover(d, now);
    _rolloverEvent(d, now);
    state = d;
    Audio.configure(sfx: d.sfxVolume, music: d.musicVolume);
    loaded = true;
    await _repo.save(d);
  }

  void _rollover(SaveData d, DateTime now) {
    final dk = _dayKey(now);
    final wk = _weekKey(now);
    // Anti clock-abuse sederhana: jika jam mundur, jangan reset progress.
    if (d.dayKey.isEmpty || dk.compareTo(d.dayKey) > 0) {
      for (final id in d.dailyIds) {
        d.missions.remove(id);
      }
      final idx = List<int>.generate(kDailyPool.length, (i) => i);
      var seed = dk.hashCode.abs();
      for (var i = idx.length - 1; i > 0; i--) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        final j = seed % (i + 1);
        final t = idx[i];
        idx[i] = idx[j];
        idx[j] = t;
      }
      d.dailyIds = idx.take(3).map((i) => kDailyPool[i].id).toList();
      d.dayKey = dk;
    }
    if (d.weekKey.isEmpty || wk.compareTo(d.weekKey) > 0) {
      for (final id in d.weeklyIds) {
        d.missions.remove(id);
      }
      d.weeklyIds = kWeeklyPool.map((m) => m.id).toList();
      d.weekKey = wk;
    }
  }

  /// Waktu efektif tidak pernah mundur (anti clock-abuse sederhana, PRD §15.4).
  int _effNow(SaveData d, DateTime now) {
    final t = now.millisecondsSinceEpoch;
    return t > d.lastSeenMs ? t : d.lastSeenMs;
  }

  /// Buat event minggu ini bila belum ada; buang event yang lewat masa claim.
  /// Seed event aktif tersimpan, tidak dihitung ulang (PRD §16.10).
  void _rolloverEvent(SaveData d, DateTime now) {
    final t = _effNow(d, now);
    d.lastSeenMs = t;
    final cur = EventDef.forDate(DateTime.fromMillisecondsSinceEpoch(t));
    d.events.putIfAbsent(
        cur.id,
        () => EventProgress(
            id: cur.id, seed: cur.seed, startMs: cur.startMs, endMs: cur.endMs));
    d.events.removeWhere((_, e) => !e.isClaimable(t));
  }

  /// Event yang sedang berjalan (null bila belum ada).
  EventProgress? get activeEvent {
    final t = _effNow(state, DateTime.now());
    for (final e in state.events.values) {
      if (e.isActive(t)) return e;
    }
    return null;
  }

  Future<void> refreshEvents() async {
    final d = state.copy();
    _rolloverEvent(d, DateTime.now());
    await _commit(d);
  }

  // --------------------------------------------------------------- League

  Future<void> startLeagueSeason(List<CharacterDef> roster) async {
    final d = state.copy();
    d.league = LeagueState.create(
      division: d.leagueDivision,
      playerId: d.selected,
      pool: roster.map((c) => c.id).toList(),
      seed: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
    );
    await _commit(d);
  }

  /// Tutup musim yang selesai: terapkan promosi/degradasi lalu bersihkan.
  Future<void> closeLeagueSeason() async {
    final d = state.copy();
    final l = d.league;
    if (l == null) return;
    if (!l.active) d.leagueDivision = l.nextDivision;
    d.league = null;
    await _commit(d);
  }

  Future<void> reportLeagueResult(bool won, List<CharacterDef> roster) async {
    final d = state.copy();
    final l = d.league;
    if (l == null || !l.active) return;
    final rating = {for (final r in roster) r.id: r.base.fold<int>(0, (a, b) => a + b)};
    l.report(playerWon: won, rating: rating);
    d.coins += leagueMatchCoins(l.division, won);
    if (!l.active) {
      d.coins += leagueSeasonCoins(l.lastPosition);
      if (l.division == 1 && l.lastPosition == 1) {
        d.inventory.add('trophy_league_${DateTime.now().year}');
        d.cosmeticTokens += 15;
        d.totals['leagueTitles'] = (d.totals['leagueTitles'] ?? 0) + 1;
      }
    }
    await _commit(d);
  }

  // ------------------------------------------------------------------ Cup

  Future<void> startCup(int size, List<CharacterDef> roster) async {
    final d = state.copy();
    d.cup = CupState.create(
      size: size,
      playerId: d.selected,
      pool: roster.map((c) => c.id).toList(),
      seed: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
    );
    await _commit(d);
  }

  Future<void> abandonCup() async {
    final d = state.copy();
    d.cup = null;
    await _commit(d);
  }

  /// Laporkan hasil match Cup pemain. Hadiah diberikan tepat sekali per babak
  /// karena status Cup disimpan sebelum UI menampilkan hasil.
  Future<void> reportCupResult(bool won, List<CharacterDef> roster) async {
    final d = state.copy();
    final c = d.cup;
    if (c == null || !c.active) return;
    final rating = {for (final r in roster) r.id: r.base.fold<int>(0, (a, b) => a + b)};
    final round = c.round;
    c.report(playerWon: won, rating: rating);
    if (won) d.coins += cupRoundCoins(round);
    if (c.status == 'champion') {
      d.coins += kCupChampionCoins;
      d.cosmeticTokens += kCupChampionTokens;
      d.inventory.add('trophy_cup_${c.size}');
      d.totals['cupTitles'] = (d.totals['cupTitles'] ?? 0) + 1;
    }
    await _commit(d);
  }

  /// Claim reward event: idempoten, hanya sampai grace period selesai.
  Future<bool> claimEventReward(String eventId, int index) async {
    if (index < 0 || index >= kEventTrack.length) return false;
    final d = state.copy();
    final e = d.events[eventId];
    final t = _effNow(d, DateTime.now());
    if (e == null || !e.isClaimable(t)) return false;
    final r = kEventTrack[index];
    if (e.points < r.points || e.claimed.contains(index)) return false;
    e.claimed.add(index);
    _ev(d, 'event_reward_claimed');
    d.coins += r.coins;
    d.cosmeticTokens += r.tokens;
    final item = e.def.itemId(r);
    if (item.isNotEmpty) d.inventory.add(item);
    d.lastSeenMs = t;
    await _commit(d);
    Audio.sfx('ui_claim');
    return true;
  }

  /// Claim satu level mastery berikutnya untuk [charId] (PRD §15.6).
  Future<bool> claimMastery(String charId) async {
    final d = state.copy();
    final m = d.mastery[charId];
    if (m == null || !m.canClaim) return false;
    final def = kMastery[m.claimed];
    m.claimed += 1;
    d.coins += def.reward;
    d.inventory.add('title_${charId}_${def.level}');
    if (def.level == kMastery.length) d.inventory.add('colorway_${charId}_mastery');
    await _commit(d);
    Audio.sfx('ui_claim');
    return true;
  }

  void _applyMastery(SaveData d, MatchRecord r) {
    final m = d.mastery.putIfAbsent(r.charId, () => MasteryProgress());
    final s = r.stats;
    if (r.mode != 'training') {
      m.add('matches', 1);
      m.add('points', r.scoreFor);
    }
    m.add('touches', s.legalTouches);
    m.add('ultimates', s.ultimates);
    m.add('counters', s.goodCounters + s.perfectCounters);
  }

  void _addTotal(SaveData d, String k, int n) {
    if (n > 0) d.totals[k] = (d.totals[k] ?? 0) + n;
  }

  int _applyEvent(SaveData d, MatchRecord r) {
    final t = _effNow(d, DateTime.now());
    d.lastSeenMs = t;
    for (final e in d.events.values) {
      if (!e.isActive(t)) continue;
      final pts = e.def.pointsFor(EventMatch(
        mode: r.mode,
        charId: r.charId,
        won: r.won,
        scoreFor: r.scoreFor,
        counters: r.stats.goodCounters + r.stats.perfectCounters,
        ultimates: r.stats.ultimates,
        wave: r.wave,
      ));
      e.points += pts;
      return pts;
    }
    return 0;
  }

  Future<void> _commit(SaveData d) async {
    state = d;
    await _repo.save(d);
  }

  Future<void> select(String id) async {
    final d = state.copy();
    if (!d.owned.contains(id)) return;
    d.selected = id;
    _ev(d, 'character_selected');
    await _commit(d);
  }

  Future<bool> buy(CharacterDef c) async {
    final d = state.copy();
    if (d.owned.contains(c.id) || c.unlock == 'mission') return false;
    if (d.coins < c.price) return false;
    d.coins -= c.price;
    d.owned.add(c.id);
    _ev(d, 'character_unlocked');
    await _commit(d);
    return true;
  }

  Future<bool> upgrade(CharacterDef c, int attr) async {
    final d = state.copy();
    if (!d.owned.contains(c.id)) return false;
    final cur = d.currentStats(c);
    if (cur[attr] >= c.cap[attr]) return false;
    final steps = d.upgradeSteps(c.id);
    final cost = c.upgradeCost(steps[attr]);
    if (d.coins < cost) return false;
    d.coins -= cost;
    steps[attr] += 1;
    d.upgrades[c.id] = steps;
    _ev(d, 'attribute_upgraded');
    await _commit(d);
    return true;
  }

  Future<void> setSettings({
    double? shake,
    double? buttonScale,
    int? durationSec,
    String? stadium,
    double? sfxVolume,
    double? musicVolume,
    bool? handFault,
    String? controlStyle,
    bool? lowVfx,
  }) async {
    final d = state.copy();
    if (shake != null) d.shake = shake;
    if (buttonScale != null) d.buttonScale = buttonScale;
    if (durationSec != null) d.durationSec = durationSec;
    if (stadium != null) d.stadium = stadium;
    if (sfxVolume != null) d.sfxVolume = sfxVolume;
    if (musicVolume != null) d.musicVolume = musicVolume;
    if (handFault != null) d.handFault = handFault;
    if (controlStyle != null) d.controlStyle = controlStyle;
    if (lowVfx != null) d.lowVfx = lowVfx;
    Audio.configure(sfx: d.sfxVolume, music: d.musicVolume);
    await _commit(d);
  }

  Future<void> finishTutorial() async {
    final d = state.copy();
    d.tutorialDone = true;
    _ev(d, 'tutorial_completed');
    await _commit(d);
  }

  void _bump(SaveData d, String objective, int amount) {
    if (amount <= 0) return;
    for (final m in allMissionDefs()) {
      if (m.objective != objective) continue;
      if (m.type == 'daily' && !d.dailyIds.contains(m.id)) continue;
      if (m.type == 'weekly' && !d.weeklyIds.contains(m.id)) continue;
      final p = d.missions.putIfAbsent(m.id, () => MissionProgress());
      if (p.claimed) continue;
      p.value = (p.value + amount).clamp(0, m.target);
    }
  }

  Future<MatchReward> recordMatch(MatchRecord r) async {
    final d = state.copy();
    final before = <String>{};
    for (final m in allMissionDefs()) {
      final p = d.missions[m.id];
      if (p != null && p.value >= m.target) before.add(m.id);
    }
    final s = r.stats;
    final isTraining = r.mode == 'training';
    _ev(d, 'match_finished');
    _ev(d, 'ultimate_used', s.ultimates);
    _ev(d, 'counter_good', s.goodCounters);
    _ev(d, 'counter_perfect', s.perfectCounters);

    _bump(d, 'jumps', s.jumps);
    _bump(d, 'kicks', s.kicks);
    _bump(d, 'touches', s.legalTouches);
    _bump(d, 'aerial', s.aerialContacts);
    _bump(d, 'ultimates', s.ultimates);
    _bump(d, 'counters', s.goodCounters + s.perfectCounters);
    if (s.energyFilled) _bump(d, 'energyFilled', 1);

    var coins = 0;
    if (!isTraining) {
      _bump(d, 'matches', 1);
      _bump(d, 'points', r.scoreFor);
      if (r.won) _bump(d, 'wins', 1);
      d.matchesPlayed += 1;
      if (r.won) d.wins += 1;
      coins = 30 + (r.won ? 50 : 0) + r.scoreFor * 5;
      if (r.mode == 'endless') coins += 20 * r.wave;
      d.history.add({
        'mode': r.mode,
        'char': r.charId,
        'opp': r.oppId,
        'for': r.scoreFor,
        'against': r.scoreAgainst,
        'won': r.won,
        't': DateTime.now().millisecondsSinceEpoch,
      });
      if (d.history.length > 50) {
        d.history = d.history.sublist(d.history.length - 50);
      }
    } else {
      coins = 10;
    }
    d.coins += coins;
    _rolloverEvent(d, DateTime.now());
    _applyMastery(d, r);
    final evPts = _applyEvent(d, r);
    if (!isTraining) {
      _addTotal(d, 'matches', 1);
      _addTotal(d, 'wins', r.won ? 1 : 0);
      _addTotal(d, 'points', r.scoreFor);
    }
    _addTotal(d, 'touches', s.legalTouches);
    _addTotal(d, 'goodCounters', s.goodCounters);
    _addTotal(d, 'perfectCounters', s.perfectCounters);
    _addTotal(d, 'ultimates', s.ultimates);
    _addTotal(d, 'longestRally',
        s.longestRally > (d.totals['longestRally'] ?? 0)
            ? s.longestRally - (d.totals['longestRally'] ?? 0)
            : 0);

    final done = <String>[];
    for (final m in allMissionDefs()) {
      final p = d.missions[m.id];
      if (p != null && p.value >= m.target && !before.contains(m.id)) {
        done.add(m.title);
      }
    }
    await _commit(d);
    return MatchReward(coins, done, eventPoints: evPts);
  }

  Future<void> recordEndless(int score) async {
    if (score <= state.bestEndless) return;
    final d = state.copy();
    d.bestEndless = score;
    await _commit(d);
  }

  /// Claim idempotent: progress disimpan sebelum UI menampilkan sukses (PRD §15.8).
  Future<bool> claim(MissionDef m) async {
    final d = state.copy();
    final p = d.missions[m.id];
    if (p == null || p.claimed || p.value < m.target) return false;
    p.claimed = true;
    _ev(d, 'mission_claimed');
    d.coins += m.reward;
    if (m.unlockChar.isNotEmpty) d.owned.add(m.unlockChar);
    await _commit(d);
    Audio.sfx('ui_claim');
    return true;
  }
}
