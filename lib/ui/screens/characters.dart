import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/characters.dart';
import '../../state/profile.dart';
import '../widgets/pixel.dart';
import 'home.dart' show CoinBadge;

class CharacterScreen extends ConsumerStatefulWidget {
  const CharacterScreen({super.key});
  @override
  ConsumerState<CharacterScreen> createState() => _CharState();
}

class _CharState extends ConsumerState<CharacterScreen> {
  String? viewId;

  @override
  Widget build(BuildContext context) {
    final rosterAsync = ref.watch(rosterProvider);
    final p = ref.watch(profileProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text('KARAKTER & SHOP', style: titleStyle(22)),
        backgroundColor: kBg,
        actions: const [Padding(padding: EdgeInsets.only(right: 16), child: CoinBadge())],
      ),
      body: rosterAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (roster) {
          final cur = roster.byId(viewId ?? p.selected);
          return Row(children: [
            Expanded(
              flex: 5,
              child: GridView.count(
                crossAxisCount: 4,
                padding: const EdgeInsets.all(10),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.9,
                children: [
                  for (final c in roster.list)
                    GestureDetector(
                      onTap: () => setState(() => viewId = c.id),
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF211C45),
                          border: Border.all(
                              color: c.id == cur.id ? kGold : const Color(0xFF3A3470),
                              width: c.id == cur.id ? 3 : 1),
                        ),
                        child: Stack(alignment: Alignment.center, children: [
                          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Portrait(c.id, size: 56, dim: !p.owned.contains(c.id)),
                            Text(c.name, style: bodyStyle.copyWith(fontSize: 11)),
                          ]),
                          if (!p.owned.contains(c.id))
                            const Positioned(top: 2, right: 2, child: Icon16(kIconLock, size: 18)),
                          if (p.selected == c.id)
                            const Positioned(top: 2, left: 2, child: Icon16(kIconCheck, size: 18)),
                        ]),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(flex: 5, child: _detail(context, cur, p)),
          ]);
        },
      ),
    );
  }

  Widget _detail(BuildContext context, CharacterDef c, dynamic p) {
    final owned = (p.owned as Set<String>).contains(c.id);
    final stats = p.currentStats(c) as List<int>;
    final steps = p.upgradeSteps(c.id) as List<int>;
    final n = ref.read(profileProvider.notifier);
    const icons = [kIconPower, kIconSpeed, kIconJump, kIconControl, kIconSkill];
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 10, 10),
      child: PanelBox(
        padding: const EdgeInsets.all(12),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Portrait(c.id, size: 80),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${c.name} — ${c.country}', style: titleStyle(16)),
                  Text(c.archetype, style: bodyStyle),
                  Text('Ultimate: ${c.ultimate}', style: bodyStyle),
                  Text('Counter: ${c.counter}', style: bodyStyle),
                ]),
              ),
            ]),
            const SizedBox(height: 8),
            for (var i = 0; i < 5; i++) _statRow(c, i, icons[i], stats, steps, owned, n),
            const SizedBox(height: 8),
            Center(child: _action(c, owned, p.coins as int, n)),
          ]),
        ),
      ),
    );
  }

  Widget _statRow(CharacterDef c, int i, int icon, List<int> stats, List<int> steps,
      bool owned, ProfileNotifier n) {
    final cur = stats[i];
    final cap = c.cap[i];
    final atCap = cur >= cap;
    final cost = c.upgradeCost(steps[i]);
    final coins = ref.read(profileProvider).coins;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Icon16(icon, size: 20),
        SizedBox(width: 62, child: Text(attrNames[i], style: bodyStyle.copyWith(fontSize: 12))),
        Expanded(
          child: Stack(children: [
            Container(height: 12, color: const Color(0xFF0B0A18)),
            FractionallySizedBox(
              widthFactor: (cur / 130).clamp(0.0, 1.0),
              child: Container(height: 12, color: const Color(0xFF3CDDA0)),
            ),
            // penanda hard cap
            Positioned(
              left: 0,
              right: 0,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: (cap / 130).clamp(0.0, 1.0),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(width: 2, height: 12, color: kGold),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 6),
        SizedBox(width: 62, child: Text('$cur/$cap', style: bodyStyle.copyWith(fontSize: 12))),
        if (owned)
          SizedBox(
            width: 70,
            height: 28,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: (atCap || coins < cost) ? null : () => n.upgrade(c, i),
              child: Text(atCap ? 'MAX' : '+1 $cost', style: const TextStyle(fontSize: 11)),
            ),
          ),
      ]),
    );
  }

  Widget _action(CharacterDef c, bool owned, int coins, ProfileNotifier n) {
    if (owned) {
      final sel = ref.read(profileProvider).selected == c.id;
      return PixelButton(
          label: sel ? 'TERPILIH' : 'PILIH',
          enabled: !sel,
          width: 200,
          height: 48,
          onTap: () => n.select(c.id));
    }
    if (c.unlock == 'mission') {
      return const Text('Buka lewat rantai Misi', style: bodyStyle);
    }
    return PixelButton(
      label: 'BELI ${c.price}',
      enabled: coins >= c.price,
      width: 200,
      height: 48,
      onTap: () async {
        final ok = await n.buy(c);
        if (ok && mounted) await n.select(c.id);
      },
    );
  }
}
