import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/progression.dart';
import '../../state/profile.dart';
import '../widgets/pixel.dart';
import 'home.dart' show CoinBadge;

String _remain(int ms) {
  final d = Duration(milliseconds: ms);
  if (d.isNegative || ms <= 0) return 'berakhir';
  if (d.inDays >= 1) return '${d.inDays} hari ${d.inHours % 24} jam';
  return '${d.inHours} jam ${d.inMinutes % 60} menit';
}

/// Weekly Event offline (PRD §16): reward track transparan, tanpa gacha.
class EventScreen extends ConsumerStatefulWidget {
  const EventScreen({super.key});
  @override
  ConsumerState<EventScreen> createState() => _EventState();
}

class _EventState extends ConsumerState<EventScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(profileProvider.notifier).refreshEvents());
  }

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(profileProvider);
    final n = ref.read(profileProvider.notifier);
    final now = DateTime.now().millisecondsSinceEpoch;
    final evs = p.events.values.toList()
      ..sort((a, b) => b.startMs.compareTo(a.startMs));
    return Scaffold(
      appBar: AppBar(
        title: Text('EVENT MINGGUAN', style: titleStyle(22)),
        backgroundColor: kBg,
        actions: const [Padding(padding: EdgeInsets.only(right: 16), child: CoinBadge())],
      ),
      body: evs.isEmpty
          ? const Center(child: Text('Memuat event...', style: bodyStyle))
          : ListView(padding: const EdgeInsets.all(12), children: [
              for (final e in evs) _eventCard(e, now, n, p.cosmeticTokens),
            ]),
    );
  }

  Widget _eventCard(EventProgress e, int now, ProfileNotifier n, int tokens) {
    final def = e.def;
    final active = e.isActive(now);
    final left = active ? e.endMs - now : (e.endMs + kEventGraceMs) - now;
    final maxPts = kEventTrack.last.points;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PanelBox(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(def.title, style: titleStyle(18))),
            Text(active ? 'Sisa: ${_remain(left)}' : 'Selesai - claim: ${_remain(left)}',
                style: bodyStyle.copyWith(fontSize: 12)),
          ]),
          const SizedBox(height: 4),
          Text(def.description, style: bodyStyle.copyWith(fontSize: 12)),
          const SizedBox(height: 6),
          Text(
              'Poin: Match +15, menang +30, +3/poin. Training tidak dihitung. Maks 120/match.',
              style: bodyStyle.copyWith(fontSize: 11, color: Colors.white70)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: LinearProgressIndicator(
                  value: (e.points / maxPts).clamp(0.0, 1.0),
                  minHeight: 10,
                  color: const Color(0xFF3CDDA0),
                  backgroundColor: const Color(0xFF0B0A18)),
            ),
            const SizedBox(width: 8),
            Text('${e.points}/$maxPts', style: bodyStyle),
            const SizedBox(width: 10),
            const Icon16(kIconToken, size: 20),
            Text(' $tokens', style: bodyStyle),
          ]),
          const SizedBox(height: 8),
          for (var i = 0; i < kEventTrack.length; i++) _rewardRow(e, i, now, n),
        ]),
      ),
    );
  }

  Widget _rewardRow(EventProgress e, int i, int now, ProfileNotifier n) {
    final r = kEventTrack[i];
    final done = e.claimed.contains(i);
    final reached = e.points >= r.points;
    final extra = [
      r.label,
      if (r.kind != 'coins' && r.coins > 0) '${r.coins} koin',
      if (r.tokens > 0) '${r.tokens} token',
    ].join(' + ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        SizedBox(width: 70, child: Text('${r.points} poin', style: bodyStyle.copyWith(fontSize: 12))),
        Expanded(child: Text(extra, style: bodyStyle.copyWith(fontSize: 12))),
        if (done)
          const Icon16(kIconCheck, size: 24)
        else
          SizedBox(
            width: 90,
            height: 32,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: (reached && e.isClaimable(now))
                  ? () => n.claimEventReward(e.id, i)
                  : null,
              child: Text(reached ? 'KLAIM' : 'TERKUNCI',
                  style: const TextStyle(fontSize: 11)),
            ),
          ),
      ]),
    );
  }
}
