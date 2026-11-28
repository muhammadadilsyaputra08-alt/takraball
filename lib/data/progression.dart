// Logika progression murni Dart (tanpa Flutter): Mastery (PRD §15.6) dan
// Weekly Event offline (PRD §16). Mudah di-unit-test.

// ------------------------------------------------------------------ Mastery

class MasteryLevelDef {
  const MasteryLevelDef(
      this.level, this.objective, this.target, this.reward, this.title);
  final int level;
  final String objective;
  final int target;
  final int reward;
  final String title;
}

/// PRD §15.6. Mastery tidak menambah hard cap / power; hanya koin + title.
const List<MasteryLevelDef> kMastery = [
  MasteryLevelDef(1, 'matches', 3, 100, 'Pemula'),
  MasteryLevelDef(2, 'touches', 10, 120, 'Penjaga Ritme'),
  MasteryLevelDef(3, 'points', 10, 150, 'Pencetak Poin'),
  MasteryLevelDef(4, 'ultimates', 5, 200, 'Pemicu Ultimate'),
  MasteryLevelDef(5, 'counters', 5, 300, 'Ahli Counter'),
];

class MasteryProgress {
  MasteryProgress({Map<String, int>? counts, this.claimed = 0})
      : counts = counts ?? {};
  final Map<String, int> counts;
  int claimed; // jumlah level yang sudah di-claim (berurutan)

  void add(String objective, int n) {
    if (n <= 0) return;
    counts[objective] = (counts[objective] ?? 0) + n;
  }

  /// Level yang syaratnya terpenuhi secara berurutan.
  int get reached {
    var n = 0;
    for (final d in kMastery) {
      if ((counts[d.objective] ?? 0) >= d.target) {
        n++;
      } else {
        break;
      }
    }
    return n;
  }

  bool get canClaim => claimed < reached;

  Map<String, dynamic> toJson() => {'counts': counts, 'claimed': claimed};
  factory MasteryProgress.fromJson(Map<String, dynamic> j) => MasteryProgress(
        counts: ((j['counts'] as Map?) ?? {})
            .map((k, v) => MapEntry(k as String, (v as num).toInt())),
        claimed: (j['claimed'] as num?)?.toInt() ?? 0,
      );
}

// ------------------------------------------------------------- Weekly Event

const int kEventVersion = 1;
const int kEventGraceMs = 24 * 60 * 60 * 1000; // PRD §16.7

/// Hanya id karakter & kode negara yang dipakai event (data statis agar seed
/// stabil walau roster bertambah).
const List<String> kEventChars = [
  'raka', 'aiman', 'niran', 'minh', 'tala', 'jiawei',
  'haziq', 'sreynich', 'kham', 'thiri', 'lita',
];
const List<String> kEventFlags = [
  'ID', 'MY', 'TH', 'VN', 'PH', 'SG', 'BN', 'KH', 'LA', 'MM', 'TL',
];
const List<String> kEventTypes = ['spotlight', 'endless', 'skill', 'personal'];

/// Hash deterministik (FNV-1a sederhana), tidak bergantung String.hashCode.
int eventSeed(int year, int week, int version) {
  var h = 0x811C9DC5;
  for (final v in [year, week, version]) {
    h ^= (v & 0xFFFFFFFF);
    h = (h * 0x01000193) & 0xFFFFFFFF;
    h ^= (h >> 13);
    h = (h * 0x5bd1e995) & 0xFFFFFFFF;
  }
  return h & 0x7FFFFFFF;
}

/// Minggu ISO-8601 (tahun, minggu), dihitung dalam UTC agar bebas DST.
({int year, int week}) isoWeek(DateTime d) {
  final day = DateTime.utc(d.year, d.month, d.day);
  final thursday = day.add(Duration(days: 4 - day.weekday));
  final jan1 = DateTime.utc(thursday.year, 1, 1);
  final week = (thursday.difference(jan1).inDays ~/ 7) + 1;
  return (year: thursday.year, week: week);
}

/// Senin 00:00 waktu lokal pada minggu [d].
DateTime weekStart(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// Minggu 23:59 waktu lokal (PRD §16.7).
DateTime weekEnd(DateTime start) =>
    DateTime(start.year, start.month, start.day + 7)
        .subtract(const Duration(minutes: 1));

class EventReward {
  const EventReward(this.points, this.kind, {this.coins = 0, this.tokens = 0});
  final int points;
  final String kind; // coins | badge | flag | colorway | stadium
  final int coins;
  final int tokens;

  String get label => switch (kind) {
        'coins' => '$coins koin',
        'badge' => 'Badge profil',
        'flag' => 'Bendera kosmetik',
        'colorway' => 'Colorway karakter',
        'stadium' => 'Stadion kosmetik',
        _ => kind,
      };
}

/// Reward track transparan (PRD §16.9). Semua kosmetik/koin, tanpa power.
const List<EventReward> kEventTrack = [
  EventReward(0, 'coins', coins: 50),
  EventReward(100, 'badge', tokens: 5),
  EventReward(250, 'flag', tokens: 10),
  EventReward(450, 'colorway', tokens: 15),
  EventReward(700, 'stadium', coins: 150, tokens: 20),
];

class EventMatch {
  const EventMatch({
    required this.mode,
    required this.charId,
    required this.won,
    required this.scoreFor,
    required this.counters,
    required this.ultimates,
    required this.wave,
  });
  final String mode; // training | endless | match
  final String charId;
  final bool won;
  final int scoreFor;
  final int counters;
  final int ultimates;
  final int wave;
}

class EventDef {
  EventDef({
    required this.id,
    required this.seed,
    required this.startMs,
    required this.endMs,
  });

  final String id;
  final int seed;
  final int startMs;
  final int endMs;

  // Semua variasi diturunkan dari seed tersimpan -> tidak berubah saat app
  // di-update (PRD §16.10).
  String get type => kEventTypes[seed % kEventTypes.length];
  String get spotlightId => kEventChars[(seed ~/ 7) % kEventChars.length];
  String get flagCode => kEventFlags[(seed ~/ 13) % kEventFlags.length];

  String get title => switch (type) {
        'spotlight' => 'Spotlight: ${_cap(spotlightId)}',
        'endless' => 'Endless Challenge',
        'skill' => 'Skill Trial',
        _ => 'Target Pribadi',
      };

  String get description => switch (type) {
        'spotlight' =>
          'Main dengan ${_cap(spotlightId)}: poin event x1.5. Karakter tidak dikunci event.',
        'endless' => 'Mode Endless memberi +10 poin per wave yang dicapai.',
        'skill' => 'Setiap Counter dan Ultimate sukses memberi +8 poin.',
        _ => 'Cetak 5+ poin dalam satu match untuk bonus +20 poin.',
      };

  String itemId(EventReward r) => switch (r.kind) {
        'badge' => 'badge_$id',
        'flag' => 'flag_$flagCode',
        'colorway' => 'colorway_${spotlightId}_$id',
        'stadium' => 'stadium_$id',
        _ => '',
      };

  /// Poin event untuk satu match. Training = 0 (anti-farm), cap 120/match.
  int pointsFor(EventMatch m) {
    if (m.mode == 'training') return 0;
    var p = 15 + (m.won ? 30 : 0) + m.scoreFor * 3;
    switch (type) {
      case 'endless':
        if (m.mode == 'endless') p += 10 * m.wave;
      case 'skill':
        p += 8 * (m.counters + m.ultimates);
      case 'personal':
        if (m.scoreFor >= 5) p += 20;
      case 'spotlight':
        if (m.charId == spotlightId) p = (p * 1.5).round();
    }
    return p.clamp(0, 120);
  }

  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static EventDef forDate(DateTime now, {int version = kEventVersion}) {
    final w = isoWeek(now);
    final start = weekStart(now);
    final end = weekEnd(start);
    return EventDef(
      id: 'ev_${w.year}_w${w.week.toString().padLeft(2, '0')}_v$version',
      seed: eventSeed(w.year, w.week, version),
      startMs: start.millisecondsSinceEpoch,
      endMs: end.millisecondsSinceEpoch,
    );
  }
}

class EventProgress {
  EventProgress({
    required this.id,
    required this.seed,
    required this.startMs,
    required this.endMs,
    this.version = kEventVersion,
    this.points = 0,
    Set<int>? claimed,
  }) : claimed = claimed ?? {};

  final String id;
  final int seed;
  final int startMs;
  final int endMs;
  final int version;
  int points;
  final Set<int> claimed; // indeks pada kEventTrack

  EventDef get def =>
      EventDef(id: id, seed: seed, startMs: startMs, endMs: endMs);

  bool isActive(int nowMs) => nowMs >= startMs && nowMs <= endMs;
  bool isClaimable(int nowMs) => nowMs <= endMs + kEventGraceMs;

  Map<String, dynamic> toJson() => {
        'id': id,
        'seed': seed,
        'startMs': startMs,
        'endMs': endMs,
        'version': version,
        'points': points,
        'claimed': claimed.toList(),
      };

  factory EventProgress.fromJson(Map<String, dynamic> j) => EventProgress(
        id: j['id'] as String,
        seed: (j['seed'] as num).toInt(),
        startMs: (j['startMs'] as num).toInt(),
        endMs: (j['endMs'] as num).toInt(),
        version: (j['version'] as num?)?.toInt() ?? kEventVersion,
        points: (j['points'] as num?)?.toInt() ?? 0,
        claimed: ((j['claimed'] as List?) ?? [])
            .map((e) => (e as num).toInt())
            .toSet(),
      );
}
