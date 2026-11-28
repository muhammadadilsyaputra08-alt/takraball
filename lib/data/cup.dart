import 'dart:math' as math;

/// Cup knockout offline (PRD §14.5). Logika murni Dart, deterministik dari seed.
class CupState {
  CupState({
    required this.size,
    required this.playerId,
    required this.seed,
    required List<String> alive,
    this.round = 0,
    this.status = 'active',
    List<List<String>>? history,
  })  : alive = List<String>.from(alive),
        history = history ?? [];

  final int size; // 4 atau 8 (roster MVP = 11 karakter, 16 butuh duplikat)
  final String playerId;
  final int seed;
  List<String> alive; // peserta babak ini; pasangan = (0,1),(2,3),...
  int round;
  String status; // active | champion | eliminated
  final List<List<String>> history; // pemenang tiap babak selesai

  bool get active => status == 'active';

  String get roundName {
    final n = alive.length;
    if (n <= 2) return 'Final';
    if (n == 4) return 'Semifinal';
    if (n == 8) return 'Perempat Final';
    return 'Babak ${round + 1}';
  }

  /// Lawan pemain pada babak ini.
  String get opponentId {
    final i = alive.indexOf(playerId);
    return alive[i ^ 1];
  }

  /// Buat bracket: pemain + (size-1) peserta acak dari [pool] (tanpa pemain).
  static CupState create({
    required int size,
    required String playerId,
    required List<String> pool,
    required int seed,
  }) {
    final rng = math.Random(seed);
    final others = pool.where((e) => e != playerId).toList()..shuffle(rng);
    final field = [playerId, ...others.take(size - 1)]..shuffle(rng);
    return CupState(size: size, playerId: playerId, seed: seed, alive: field);
  }

  /// Catat hasil match pemain, simulasikan pertandingan lain, maju satu babak.
  /// [rating] = kekuatan relatif karakter (mis. jumlah base stat).
  void report({required bool playerWon, required Map<String, int> rating}) {
    if (!active) return;
    final winners = <String>[];
    for (var i = 0; i < alive.length; i += 2) {
      final a = alive[i], b = alive[i + 1];
      if (a == playerId || b == playerId) {
        winners.add(playerWon ? playerId : (a == playerId ? b : a));
      } else {
        final rng = math.Random(seed * 31 + round * 7 + i);
        final ra = (rating[a] ?? 450).toDouble(), rb = (rating[b] ?? 450).toDouble();
        // Selisih kecil -> hasil hampir acak; tetap ada upset.
        final pa = 0.5 + ((ra - rb) / 100).clamp(-0.2, 0.2);
        winners.add(rng.nextDouble() < pa ? a : b);
      }
    }
    history.add(winners);
    if (!playerWon) {
      status = 'eliminated';
      return;
    }
    if (winners.length == 1) {
      status = 'champion';
      alive = winners;
      return;
    }
    alive = winners;
    round += 1;
  }

  Map<String, dynamic> toJson() => {
        'size': size,
        'playerId': playerId,
        'seed': seed,
        'alive': alive,
        'round': round,
        'status': status,
        'history': history,
      };

  factory CupState.fromJson(Map<String, dynamic> j) => CupState(
        size: (j['size'] as num).toInt(),
        playerId: j['playerId'] as String,
        seed: (j['seed'] as num).toInt(),
        alive: (j['alive'] as List).cast<String>(),
        round: (j['round'] as num?)?.toInt() ?? 0,
        status: (j['status'] as String?) ?? 'active',
        history: ((j['history'] as List?) ?? [])
            .map((e) => (e as List).cast<String>())
            .toList(),
      );
}

/// Hadiah Cup (koin/token/trofi kosmetik, tanpa power).
int cupRoundCoins(int round) => 40 * (round + 1);
const int kCupChampionCoins = 300;
const int kCupChampionTokens = 15;
