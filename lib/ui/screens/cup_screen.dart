import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/characters.dart';
import '../../data/cup.dart';
import '../../game/controllers.dart';
import '../../state/profile.dart';
import '../widgets/pixel.dart';
import 'home.dart' show CoinBadge, showTutorial;
import 'match_screen.dart';

/// Cup knockout offline (PRD §14.5): 4 atau 8 peserta, AI makin kuat per babak.
class CupScreen extends ConsumerWidget {
  const CupScreen({super.key, required this.ai});
  final AiProfile ai;

  Future<void> _play(BuildContext context, WidgetRef ref, CupState c) async {
    final p = ref.read(profileProvider);
    if (!p.tutorialDone) await showTutorial(context, ref);
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MatchScreen(
        args: MatchArgs(
          mode: 'cup',
          oppId: c.opponentId,
          ai: ai,
          wave: c.round + 1,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider);
    final n = ref.read(profileProvider.notifier);
    final roster = ref.watch(rosterProvider).valueOrNull;
    final c = p.cup;
    return Scaffold(
      appBar: AppBar(
        title: Text('CUP', style: titleStyle(22)),
        backgroundColor: kBg,
        actions: const [Padding(padding: EdgeInsets.only(right: 16), child: CoinBadge())],
      ),
      body: roster == null
          ? const Center(child: CircularProgressIndicator())
          : (c == null ? _setup(n, roster, p.owned, p.selected) : _bracket(context, ref, n, roster, c)),
    );
  }

  Widget _setup(ProfileNotifier n, Roster roster, Set<String> owned, String sel) {
    return Center(
      child: SizedBox(
        width: 420,
        child: PanelBox(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('COUNTRY TOURNAMENT', style: titleStyle(20)),
            const Text('Pilih negara yang kamu wakili (fiksi, bukan turnamen resmi):', style: bodyStyle),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in roster.list.where((c) => owned.contains(c.id)))
                ChoiceChip(
                    label: Text('${c.code} ${c.name}'),
                    selected: sel == c.id,
                    onSelected: (_) => n.select(c.id)),
            ]),
            const SizedBox(height: 8),
            const SizedBox(height: 6),
            const Text(
                'Sistem gugur. Menang tiap babak = koin; juara = 300 koin, token, dan trofi kosmetik. Tidak ada pembelian.',
                style: bodyStyle,
                textAlign: TextAlign.center),
            const SizedBox(height: 12),
            PixelButton(label: 'CUP 4 PESERTA', onTap: () => n.startCup(4, roster.list)),
            const SizedBox(height: 8),
            PixelButton(
                label: 'CUP 8 PESERTA',
                primary: false,
                onTap: () => n.startCup(8, roster.list)),
          ]),
        ),
      ),
    );
  }

  Widget _bracket(BuildContext context, WidgetRef ref, ProfileNotifier n,
      Roster roster, CupState c) {
    String nm(String id) => roster.byId(id).name;
    final finished = !c.active;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Expanded(
          flex: 6,
          child: ListView(children: [
            Text('Babak: ${c.roundName}', style: titleStyle(18)),
            const SizedBox(height: 6),
            for (var i = 0; i < c.alive.length; i += 2)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Portrait(c.alive[i], size: 36),
                  Text(' ${nm(c.alive[i])}', style: _s(c, c.alive[i])),
                  const Text('  vs  ', style: bodyStyle),
                  Portrait(c.alive[i + 1], size: 36),
                  Text(' ${nm(c.alive[i + 1])}', style: _s(c, c.alive[i + 1])),
                ]),
              ),
            if (c.history.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Pemenang babak lalu', style: titleStyle(14)),
              for (var r = 0; r < c.history.length; r++)
                Text('${r + 1}. ${c.history[r].map(nm).join(', ')}',
                    style: bodyStyle.copyWith(fontSize: 12)),
            ],
          ]),
        ),
        Expanded(
          flex: 4,
          child: Center(
            child: PanelBox(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (c.status == 'champion') ...[
                  Text('JUARA!', style: titleStyle(30)),
                  Text('+$kCupChampionCoins koin, +$kCupChampionTokens token, trofi',
                      style: bodyStyle, textAlign: TextAlign.center),
                ] else if (c.status == 'eliminated') ...[
                  Text('GUGUR', style: titleStyle(30)),
                  const Text('Coba lagi dengan bracket baru.', style: bodyStyle),
                ] else ...[
                  Text('Lawan: ${nm(c.opponentId)}', style: bodyStyle),
                  Text('Menang = +${cupRoundCoins(c.round)} koin',
                      style: bodyStyle.copyWith(fontSize: 12)),
                  const SizedBox(height: 10),
                  PixelButton(label: 'MAIN', width: 180, onTap: () => _play(context, ref, c)),
                ],
                const SizedBox(height: 8),
                PixelButton(
                    label: finished ? 'CUP BARU' : 'MENYERAH',
                    primary: false,
                    width: 180,
                    onTap: () => n.abandonCup()),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  TextStyle _s(CupState c, String id) => id == c.playerId
      ? bodyStyle.copyWith(color: kGold, fontWeight: FontWeight.w900)
      : bodyStyle;
}
