import 'dart:math' as math;

/// Local League offline (PRD §14.4): 6 tim, round-robin 5 pertandingan,
/// 4 divisi. Dua teratas naik, dua terbawah turun. Diberi label "Local League".
class LeagueState {
  LeagueState({
    required this.division,
    required this.teams,
    required this.playerId,
    required this.seed,
    this.round = 0,
    Map<String, int>? points,
    this.status = 'active',
    this.lastPosition = 0,
    this.lastOutcome = '',
  }) : points = points ?? {for (final t in teams) t: 0};

  static const int kMaxDivision = 4; // 4 = terbawah, 1 = teratas
  static const int rounds = 5;

  final int division;
  final List<String> teams; // 6 tim, teams[0] = pemain
  final String playerId;
  final int seed;
  int round;
  final Map<String, int> points;
  String status; // active | finished
  int lastPosition;
  String lastOutcome; // promoted | relegated | stayed

  bool get active => status == 'active';

  static LeagueState create({
    required int division,
    required String playerId,
    required List<String> pool,
    required int seed,
  }) {
    final rng = math.Random(seed);
    final others = pool.where((e) => e != playerId).toList()..shuffle(rng);
    return LeagueState(
        division: division,
        teams: [playerId, ...others.take(5)],
        playerId: playerId,
        seed: seed);
  }

  /// Jadwal circle-method: pasangan indeks pada ronde [r] (0..4).
  List<List<int>> pairings(int r) {
    final idx = List<int>.generate(6, (i) => i);
    // tetapkan idx[0], putar sisanya.
    final rot = idx.sublist(1);
    for (var k = 0; k < r; k++) {
      rot.insert(0, rot.removeLast());
    }
    final arr = [0, ...rot];
    return [
      for (var i = 0; i < 3; i++) [arr[i], arr[5 - i]]
    ];
  }

  String get opponentId {
    for (final p in pairings(round)) {
      if (p[0] == 0) return teams[p[1]];
      if (p[1] == 0) return teams[p[0]];
    }
    return teams[1];
  }

  /// Urutan tabel (poin, lalu id agar stabil).
  List<String> table() {
    final t = List<String>.from(teams);
    t.sort((a, b) {
      final c = (points[b] ?? 0).compareTo(points[a] ?? 0);
      return c != 0 ? c : a.compareTo(b);
    });
    return t;
  }

  void report({required bool playerWon, required Map<String, int> rating}) {
    if (!active) return;
    for (final p in pairings(round)) {
      final a = teams[p[0]], b = teams[p[1]];
      String w;
      if (p[0] == 0 || p[1] == 0) {
        w = playerWon ? playerId : (a == playerId ? b : a);
      } else {
        final rng = math.Random(seed * 17 + round * 5 + p[0] * 3 + p[1]);
        final ra = (rating[a] ?? 450).toDouble(), rb = (rating[b] ?? 450).toDouble();
        final pa = 0.5 + ((ra - rb) / 100).clamp(-0.2, 0.2);
        w = rng.nextDouble() < pa ? a : b;
      }
      points[w] = (points[w] ?? 0) + 3;
    }
    round += 1;
    if (round >= rounds) {
      status = 'finished';
      lastPosition = table().indexOf(playerId) + 1;
      if (lastPosition <= 2 && division > 1) {
        lastOutcome = 'promoted';
      } else if (lastPosition >= 5 && division < kMaxDivision) {
        lastOutcome = 'relegated';
      } else {
        lastOutcome = 'stayed';
      }
    }
  }

  /// Divisi untuk musim berikutnya.
  int get nextDivision => switch (lastOutcome) {
        'promoted' => division - 1,
        'relegated' => division + 1,
        _ => division,
      };

  Map<String, dynamic> toJson() => {
        'division': division,
        'teams': teams,
        'playerId': playerId,
        'seed': seed,
        'round': round,
        'points': points,
        'status': status,
        'lastPosition': lastPosition,
        'lastOutcome': lastOutcome,
      };

  factory LeagueState.fromJson(Map<String, dynamic> j) => LeagueState(
        division: (j['division'] as num).toInt(),
        teams: (j['teams'] as List).cast<String>(),
        playerId: j['playerId'] as String,
        seed: (j['seed'] as num).toInt(),
        round: (j['round'] as num?)?.toInt() ?? 0,
        points: ((j['points'] as Map?) ?? {})
            .map((k, v) => MapEntry(k as String, (v as num).toInt())),
        status: (j['status'] as String?) ?? 'active',
        lastPosition: (j['lastPosition'] as num?)?.toInt() ?? 0,
        lastOutcome: (j['lastOutcome'] as String?) ?? '',
      );
}

int leagueMatchCoins(int division, bool won) => (won ? 60 : 20) + (4 - division) * 10;
int leagueSeasonCoins(int position) => const [0, 300, 200, 120, 60, 30, 0][position.clamp(0, 6)];
