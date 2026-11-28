import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/characters.dart';
import '../../data/progression.dart';
import '../../state/profile.dart';
import '../widgets/pixel.dart';
import 'home.dart' show CoinBadge;

String _itemLabel(String id) {
  if (id.startsWith('title_')) {
    final parts = id.split('_'); // title_<char>_<level>
    final lv = int.tryParse(parts.last) ?? 0;
    final t = (lv >= 1 && lv <= kMastery.length) ? kMastery[lv - 1].title : id;
    return 'Title ${parts[1]}: $t';
  }
  if (id.startsWith('flag_')) return 'Bendera ${id.substring(5)}';
  if (id.startsWith('badge_')) return 'Badge event ${id.substring(6)}';
  if (id.startsWith('colorway_')) return 'Colorway ${id.substring(9)}';
  if (id.startsWith('stadium_')) return 'Stadion ${id.substring(8)}';
  return id;
}

/// Profil lokal: statistik, mastery per karakter, koleksi (PRD §18 no.14, §15.6).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider);
    final roster = ref.watch(rosterProvider).valueOrNull;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text('PROFIL', style: titleStyle(22)),
          backgroundColor: kBg,
          actions: const [Padding(padding: EdgeInsets.only(right: 16), child: CoinBadge())],
          bottom: const TabBar(tabs: [
            Tab(text: 'Statistik'),
            Tab(text: 'Mastery'),
            Tab(text: 'Koleksi'),
          ]),
        ),
        body: TabBarView(children: [
          _stats(p),
          roster == null
              ? const Center(child: CircularProgressIndicator())
              : _mastery(ref, p, roster),
          _collection(p),
        ]),
      ),
    );
  }

  Widget _stats(dynamic p) {
    final t = p.totals as Map<String, int>;
    final matches = t['matches'] ?? 0;
    final wins = t['wins'] ?? 0;
    final rate = matches == 0 ? 0 : (wins * 100 / matches).round();
    final rows = <List<String>>[
      ['Match dimainkan', '$matches'],
      ['Menang', '$wins ($rate%)'],
      ['Poin dicetak', '${t['points'] ?? 0}'],
      ['Sentuhan legal', '${t['touches'] ?? 0}'],
      ['Good Counter', '${t['goodCounters'] ?? 0}'],
      ['Perfect Counter', '${t['perfectCounters'] ?? 0}'],
      ['Ultimate dipakai', '${t['ultimates'] ?? 0}'],
      ['Rally terpanjang', '${t['longestRally'] ?? 0}'],
      ['Best Endless', '${p.bestEndless}'],
      ['Cosmetic token', '${p.cosmeticTokens}'],
    ];
    final tel = (p.telemetry as Map<String, int>).entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(r[0], style: bodyStyle)),
            Text(r[1], style: titleStyle(16)),
          ]),
        ),
      const SizedBox(height: 12),
      Text('Telemetri lokal (tidak dikirim ke mana pun)', style: titleStyle(14)),
      for (final e in tel)
        Text('${e.key}: ${e.value}', style: bodyStyle.copyWith(fontSize: 12)),
    ]);
  }

  Widget _mastery(WidgetRef ref, dynamic p, Roster roster) {
    final n = ref.read(profileProvider.notifier);
    final owned = roster.list.where((c) => (p.owned as Set<String>).contains(c.id));
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final c in owned) _masteryCard(c, p, n),
    ]);
  }

  Widget _masteryCard(CharacterDef c, dynamic p, ProfileNotifier n) {
    final m = (p.mastery as Map<String, MasteryProgress>)[c.id] ?? MasteryProgress();
    final next = m.claimed < kMastery.length ? kMastery[m.claimed] : null;
    final cur = next == null ? 0 : (m.counts[next.objective] ?? 0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PanelBox(
        padding: const EdgeInsets.all(10),
        child: Row(children: [
          Portrait(c.id, size: 56),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${c.name}  Lv ${m.claimed}/${kMastery.length}', style: titleStyle(16)),
              if (next == null)
                const Text('Mastery maksimum', style: bodyStyle)
              else ...[
                Text('Lv ${next.level}: ${next.title} (${next.objective} ${cur.clamp(0, next.target)}/${next.target})',
                    style: bodyStyle.copyWith(fontSize: 12)),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                    value: (cur / next.target).clamp(0.0, 1.0),
                    color: const Color(0xFF3CDDA0),
                    backgroundColor: const Color(0xFF0B0A18)),
                Text('Hadiah: ${next.reward} koin + title',
                    style: bodyStyle.copyWith(fontSize: 11, color: Colors.white70)),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          if (next != null)
            PixelButton(
              label: 'KLAIM',
              width: 90,
              height: 40,
              enabled: m.canClaim,
              onTap: () => n.claimMastery(c.id),
            ),
        ]),
      ),
    );
  }

  Widget _collection(dynamic p) {
    final items = ((p.inventory as Set<String>).toList())..sort();
    if (items.isEmpty) {
      return const Center(
          child: Text('Belum ada item. Selesaikan Event & Mastery.', style: bodyStyle));
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      for (final i in items)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            const Icon16(kIconCheck, size: 20),
            const SizedBox(width: 8),
            Text(_itemLabel(i), style: bodyStyle),
          ]),
        ),
    ]);
  }
}
