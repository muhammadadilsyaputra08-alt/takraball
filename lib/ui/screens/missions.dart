import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/save_data.dart';
import '../../state/profile.dart';
import '../widgets/pixel.dart';
import 'home.dart' show CoinBadge;

class MissionScreen extends ConsumerWidget {
  const MissionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider);
    final daily = kDailyPool.where((m) => p.dailyIds.contains(m.id)).toList();
    final weekly = kWeeklyPool.where((m) => p.weeklyIds.contains(m.id)).toList();
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text('MISI', style: titleStyle(22)),
          backgroundColor: kBg,
          actions: const [Padding(padding: EdgeInsets.only(right: 16), child: CoinBadge())],
          bottom: const TabBar(tabs: [
            Tab(text: 'Awal'),
            Tab(text: 'Harian'),
            Tab(text: 'Mingguan'),
            Tab(text: 'Unlock Niran'),
          ]),
        ),
        body: TabBarView(children: [
          _list(ref, p, kOnboarding),
          _list(ref, p, daily),
          _list(ref, p, weekly),
          _list(ref, p, kChain, ordered: true),
        ]),
      ),
    );
  }

  Widget _list(WidgetRef ref, SaveData p, List<MissionDef> defs, {bool ordered = false}) {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: defs.length,
      itemBuilder: (ctx, i) {
        final m = defs[i];
        final prog = p.missions[m.id] ?? MissionProgress();
        final done = prog.value >= m.target;
        final prevOk = !ordered ||
            i == 0 ||
            (p.missions[defs[i - 1].id]?.claimed ?? false);
        final canClaim = done && !prog.claimed && prevOk;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: PanelBox(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.title, style: bodyStyle),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                      value: (prog.value / m.target).clamp(0.0, 1.0),
                      color: const Color(0xFF3CDDA0),
                      backgroundColor: const Color(0xFF0B0A18)),
                  const SizedBox(height: 4),
                  Text(
                      '${prog.value}/${m.target}   Hadiah: ${m.unlockChar.isNotEmpty ? 'Karakter ${m.unlockChar}' : '${m.reward} koin'}',
                      style: bodyStyle.copyWith(fontSize: 12)),
                ]),
              ),
              const SizedBox(width: 10),
              if (prog.claimed)
                const Icon16(kIconCheck, size: 32)
              else
                PixelButton(
                  label: 'KLAIM',
                  width: 100,
                  height: 44,
                  enabled: canClaim,
                  onTap: () => ref.read(profileProvider.notifier).claim(m),
                ),
            ]),
          ),
        );
      },
    );
  }
}
