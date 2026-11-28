import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../config/characters.dart';
import 'cup.dart';
import 'league.dart';
import 'progression.dart';

const int kSaveSchema = 2;

/// Definisi misi (PRD §15). Dibuat data-driven agar mudah diperluas.
class MissionDef {
  const MissionDef(this.id, this.type, this.title, this.objective, this.target,
      this.reward,
      {this.unlockChar = ''});
  final String id;
  final String type; // onboarding | daily | weekly | chain
  final String title;
  final String objective; // kunci statistik
  final int target;
  final int reward;
  final String unlockChar;
}

const List<MissionDef> kOnboarding = [
  MissionDef('ob_jump', 'onboarding', 'Lakukan 5 jump', 'jumps', 5, 60),
  MissionDef('ob_kick', 'onboarding', 'Lakukan 5 kick legal', 'kicks', 5, 60),
  MissionDef('ob_win', 'onboarding', 'Menangkan satu match', 'wins', 1, 100),
  MissionDef('ob_energy', 'onboarding', 'Isi Energy hingga penuh',
      'energyFilled', 1, 80),
  MissionDef('ob_ult', 'onboarding', 'Gunakan Ultimate', 'ultimates', 1, 80),
  MissionDef('ob_counter', 'onboarding', 'Lakukan Good/Perfect Counter',
      'counters', 1, 100),
];

const List<MissionDef> kDailyPool = [
  MissionDef('d_matches', 'daily', 'Mainkan 2 match', 'matches', 2, 50),
  MissionDef('d_touch', 'daily', 'Lakukan 8 legal touches', 'touches', 8, 40),
  MissionDef('d_points', 'daily', 'Cetak 3 poin', 'points', 3, 50),
  MissionDef('d_counter', 'daily', '1 successful counter', 'counters', 1, 60),
  MissionDef('d_ult', 'daily', 'Gunakan Ultimate 1 kali', 'ultimates', 1, 60),
  MissionDef('d_air', 'daily', 'Lakukan 5 aerial contacts', 'aerial', 5, 70),
];

const List<MissionDef> kWeeklyPool = [
  MissionDef('w_matches', 'weekly', 'Mainkan 10 match', 'matches', 10, 300),
  MissionDef('w_wins', 'weekly', 'Raih 5 kemenangan', 'wins', 5, 350),
  MissionDef('w_counter', 'weekly', '10 Good/Perfect Counter', 'counters', 10, 400),
];

const List<MissionDef> kChain = [
  MissionDef('c_matches', 'chain', 'Chain Niran 1/3: Mainkan 3 match',
      'matches', 3, 0),
  MissionDef('c_wins', 'chain', 'Chain Niran 2/3: Raih 2 kemenangan', 'wins', 2, 0),
  MissionDef('c_counter', 'chain', 'Chain Niran 3/3: 5 Good/Perfect Counter',
      'counters', 5, 0, unlockChar: 'niran'),
];

List<MissionDef> allMissionDefs() =>
    [...kOnboarding, ...kDailyPool, ...kWeeklyPool, ...kChain];

class MissionProgress {
  MissionProgress({this.value = 0, this.claimed = false});
  int value;
  bool claimed;
  Map<String, dynamic> toJson() => {'v': value, 'c': claimed};
  factory MissionProgress.fromJson(Map<String, dynamic> j) =>
      MissionProgress(
          value: (j['v'] as num?)?.toInt() ?? 0, claimed: j['c'] == true);
}

class SaveData {
  SaveData({
    this.coins = 300,
    Set<String>? owned,
    Map<String, List<int>>? upgrades,
    Map<String, MissionProgress>? missions,
    this.selected = 'raka',
    this.bestEndless = 0,
    this.tutorialDone = false,
    this.dayKey = '',
    this.weekKey = '',
    this.shake = 1.0,
    this.buttonScale = 1.0,
    this.durationSec = 75,
    this.stadium = 'day',
    this.matchesPlayed = 0,
    this.wins = 0,
    List<Map<String, dynamic>>? history,
    List<String>? dailyIds,
    List<String>? weeklyIds,
    this.cosmeticTokens = 0,
    this.sfxVolume = 0.8,
    this.musicVolume = 0.5,
    this.handFault = false,
    this.cup,
    this.league,
    this.leagueDivision = LeagueState.kMaxDivision,
    this.controlStyle = 'dpad',
    this.lowVfx = false,
    Map<String, int>? telemetry,
    this.lastSeenMs = 0,
    Set<String>? inventory,
    Map<String, MasteryProgress>? mastery,
    Map<String, EventProgress>? events,
    Map<String, int>? totals,
  })  : owned = owned ?? {'raka', 'aiman'},
        upgrades = upgrades ?? {},
        missions = missions ?? {},
        history = history ?? [],
        dailyIds = dailyIds ?? [],
        weeklyIds = weeklyIds ?? [],
        inventory = inventory ?? {},
        mastery = mastery ?? {},
        events = events ?? {},
        totals = totals ?? {},
        telemetry = telemetry ?? {};

  int coins;
  Set<String> owned;
  Map<String, List<int>> upgrades; // jumlah upgrade per atribut
  Map<String, MissionProgress> missions;
  String selected;
  int bestEndless;
  bool tutorialDone;
  String dayKey;
  String weekKey;
  double shake;
  double buttonScale;
  int durationSec;
  String stadium;
  int matchesPlayed;
  int wins;
  List<Map<String, dynamic>> history;
  List<String> dailyIds;
  List<String> weeklyIds;
  int cosmeticTokens;
  double sfxVolume;
  double musicVolume;
  LeagueState? league; // musim Local League aktif
  int leagueDivision; // divisi pemain (4 = terbawah, 1 = teratas)
  String controlStyle; // dpad | joystick (PRD §7)
  bool lowVfx; // kualitas VFX rendah (PRD §21)
  Map<String, int> telemetry; // hitungan event analitik LOKAL (PRD §23)
  CupState? cup; // Cup aktif (null = tidak ada)
  bool handFault; // aturan lengan/tangan (PRD §6.2), default mati
  int lastSeenMs; // anti clock-abuse: waktu efektif tidak pernah mundur
  Set<String> inventory; // id item kosmetik/title/badge
  Map<String, MasteryProgress> mastery;
  Map<String, EventProgress> events;
  Map<String, int> totals; // statistik seumur hidup

  SaveData copy() => SaveData.fromJson(toJson());

  List<int> upgradeSteps(String id) =>
      upgrades[id] ?? List<int>.filled(5, 0);

  /// Current stat = base + langkah upgrade, dibatasi hard cap (PRD §8.2).
  List<int> currentStats(CharacterDef c) {
    final s = upgradeSteps(c.id);
    return List<int>.generate(
        5, (i) => (c.base[i] + s[i]).clamp(0, c.cap[i]));
  }

  Map<String, dynamic> toJson() => {
        'schema': kSaveSchema,
        'coins': coins,
        'owned': owned.toList(),
        'upgrades': upgrades.map((k, v) => MapEntry(k, v)),
        'missions': missions.map((k, v) => MapEntry(k, v.toJson())),
        'selected': selected,
        'bestEndless': bestEndless,
        'tutorialDone': tutorialDone,
        'dayKey': dayKey,
        'weekKey': weekKey,
        'shake': shake,
        'buttonScale': buttonScale,
        'durationSec': durationSec,
        'stadium': stadium,
        'matchesPlayed': matchesPlayed,
        'wins': wins,
        'history': history,
        'dailyIds': dailyIds,
        'weeklyIds': weeklyIds,
        'cosmeticTokens': cosmeticTokens,
        'sfxVolume': sfxVolume,
        'musicVolume': musicVolume,
        'handFault': handFault,
        'cup': cup?.toJson(),
        'league': league?.toJson(),
        'leagueDivision': leagueDivision,
        'controlStyle': controlStyle,
        'lowVfx': lowVfx,
        'telemetry': telemetry,
        'lastSeenMs': lastSeenMs,
        'inventory': inventory.toList(),
        'mastery': mastery.map((k, v) => MapEntry(k, v.toJson())),
        'events': events.map((k, v) => MapEntry(k, v.toJson())),
        'totals': totals,
      };

  factory SaveData.fromJson(Map<String, dynamic> j) {
    final up = <String, List<int>>{};
    (j['upgrades'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      up[k] = (v as List).map((e) => (e as num).toInt()).toList();
    });
    final ms = <String, MissionProgress>{};
    (j['missions'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      ms[k] = MissionProgress.fromJson(v as Map<String, dynamic>);
    });
    return SaveData(
      coins: (j['coins'] as num?)?.toInt() ?? 300,
      owned: ((j['owned'] as List?) ?? ['raka', 'aiman']).cast<String>().toSet(),
      upgrades: up,
      missions: ms,
      selected: (j['selected'] as String?) ?? 'raka',
      bestEndless: (j['bestEndless'] as num?)?.toInt() ?? 0,
      tutorialDone: j['tutorialDone'] == true,
      dayKey: (j['dayKey'] as String?) ?? '',
      weekKey: (j['weekKey'] as String?) ?? '',
      shake: (j['shake'] as num?)?.toDouble() ?? 1.0,
      buttonScale: (j['buttonScale'] as num?)?.toDouble() ?? 1.0,
      durationSec: (j['durationSec'] as num?)?.toInt() ?? 75,
      stadium: (j['stadium'] as String?) ?? 'day',
      matchesPlayed: (j['matchesPlayed'] as num?)?.toInt() ?? 0,
      wins: (j['wins'] as num?)?.toInt() ?? 0,
      history: ((j['history'] as List?) ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      dailyIds: ((j['dailyIds'] as List?) ?? []).cast<String>(),
      weeklyIds: ((j['weeklyIds'] as List?) ?? []).cast<String>(),
      cosmeticTokens: (j['cosmeticTokens'] as num?)?.toInt() ?? 0,
      sfxVolume: (j['sfxVolume'] as num?)?.toDouble() ?? 0.8,
      musicVolume: (j['musicVolume'] as num?)?.toDouble() ?? 0.5,
      handFault: j['handFault'] == true,
      league: j['league'] == null
          ? null
          : LeagueState.fromJson(Map<String, dynamic>.from(j['league'] as Map)),
      leagueDivision: (j['leagueDivision'] as num?)?.toInt() ?? LeagueState.kMaxDivision,
      controlStyle: (j['controlStyle'] as String?) ?? 'dpad',
      lowVfx: j['lowVfx'] == true,
      telemetry: ((j['telemetry'] as Map?) ?? {})
          .map((k, v) => MapEntry(k as String, (v as num).toInt())),
      cup: j['cup'] == null
          ? null
          : CupState.fromJson(Map<String, dynamic>.from(j['cup'] as Map)),
      lastSeenMs: (j['lastSeenMs'] as num?)?.toInt() ?? 0,
      inventory: ((j['inventory'] as List?) ?? []).cast<String>().toSet(),
      mastery: ((j['mastery'] as Map?) ?? {}).map((k, v) => MapEntry(
          k as String,
          MasteryProgress.fromJson(Map<String, dynamic>.from(v as Map)))),
      events: ((j['events'] as Map?) ?? {}).map((k, v) => MapEntry(
          k as String,
          EventProgress.fromJson(Map<String, dynamic>.from(v as Map)))),
      totals: ((j['totals'] as Map?) ?? {})
          .map((k, v) => MapEntry(k as String, (v as num).toInt())),
    );
  }
}

/// Penyimpanan lokal dengan schema version + cadangan (PRD §19.6).
class SaveRepository {
  static const _key = 'takraball_save_v1';
  static const _bak = 'takraball_save_v1_bak';

  Future<SaveData> load() async {
    final p = await SharedPreferences.getInstance();
    for (final k in [_key, _bak]) {
      final raw = p.getString(k);
      if (raw == null) continue;
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        return SaveData.fromJson(_migrate(j));
      } catch (_) {
        // coba cadangan
      }
    }
    return SaveData();
  }

  Map<String, dynamic> _migrate(Map<String, dynamic> j) {
    // schema 1 -> 2: field baru (event, mastery, inventory, totals) default
    // kosong lewat fromJson; progress lama tidak dihapus.
    j['schema'] = kSaveSchema;
    return j;
  }

  Future<void> save(SaveData d) async {
    final p = await SharedPreferences.getInstance();
    final prev = p.getString(_key);
    if (prev != null) await p.setString(_bak, prev);
    await p.setString(_key, jsonEncode(d.toJson()));
  }
}
