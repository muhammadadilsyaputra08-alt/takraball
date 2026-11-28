import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/characters.dart';
import '../../data/league.dart';
import '../../game/controllers.dart';
import '../../state/profile.dart';
import '../widgets/pixel.dart';
import 'home.dart' show CoinBadge, showTutorial;
import 'match_screen.dart';

/// Local League (PRD §14.4): bukan ranking global, hanya divisi lokal.
class LeagueScreen extends ConsumerWidget {
  const LeagueScreen({super.key, required this.ai});
  final AiProfile ai;

  Future<void> _play(BuildContext context, WidgetRef ref, LeagueState l) async {
    final p = ref.read(profileProvider);
    if (!p.tutorialDone) await showTutorial(context, ref);
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MatchScreen(
        args: MatchArgs(
          mode: 'league',
          oppId: l.opponentId,
          ai: ai,
          wave: 1 + (LeagueState.kMaxDivision - l.division) * 2 + l.round,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider);
    final n = ref.read(profileProvider.notifier);
    final roster = ref.watch(rosterProvider).valueOrNull;
    final l = p.league;
    return Scaffold(
      appBar: AppBar(
        title: Text('LOCAL LEAGUE', style: titleStyle(22)),
        backgroundColor: kBg,
        actions: const [Padding(padding: EdgeInsets.only(right: 16), child: CoinBadge())],
      ),
      body: roster == null
          ? const Center(child: CircularProgressIndicator())
          : (l == null
              ? Center(
                  child: SizedBox(
                    width: 420,
                    child: PanelBox(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('DIVISI ${p.leagueDivision}', style: titleStyle(26)),
                        const Text(
                            '5 pertandingan melawan 5 tim. Dua teratas naik divisi, dua terbawah turun. Ranking hanya lokal (bukan global).',
                            style: bodyStyle,
                            textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        PixelButton(
                            label: 'MULAI MUSIM',
                            onTap: () => n.startLeagueSeason(roster.list)),
                      ]),
                    ),
                  ),
                )
              : _season(context, ref, n, roster, l)),
    );
  }

  Widget _season(BuildContext context, WidgetRef ref, ProfileNotifier n, Roster roster,
      LeagueState l) {
    final table = l.table();
    final msg = switch (l.lastOutcome) {
      'promoted' => 'NAIK ke Divisi ${l.nextDivision}!',
      'relegated' => 'TURUN ke Divisi ${l.nextDivision}',
      _ => 'Tetap di Divisi ${l.division}',
    };
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Expanded(
          flex: 6,
          child: ListView(children: [
            Text('Divisi ${l.division} - Ronde ${(l.round + 1).clamp(1, 5)}/5',
                style: titleStyle(16)),
            for (var i = 0; i < table.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  SizedBox(width: 24, child: Text('${i + 1}', style: bodyStyle)),
                  Portrait(table[i], size: 32),
                  Expanded(
                    child: Text(' ${roster.byId(table[i]).name}',
                        style: table[i] == l.playerId
                            ? bodyStyle.copyWith(color: kGold, fontWeight: FontWeight.w900)
                            : bodyStyle),
                  ),
                  Text('${l.points[table[i]] ?? 0} poin', style: bodyStyle),
                ]),
              ),
          ]),
        ),
        Expanded(
          flex: 4,
          child: Center(
            child: PanelBox(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (l.active) ...[
                  Text('Lawan: ${roster.byId(l.opponentId).name}', style: bodyStyle),
                  Text(
                      'Menang +${leagueMatchCoins(l.division, true)} koin',
                      style: bodyStyle.copyWith(fontSize: 12)),
                  const SizedBox(height: 10),
                  PixelButton(
                      label: 'MAIN', width: 180, onTap: () => _play(context, ref, l)),
                  const SizedBox(height: 8),
                  PixelButton(
                      label: 'MENYERAH',
                      primary: false,
                      width: 180,
                      onTap: () => n.closeLeagueSeason()),
                ] else ...[
                  Text('MUSIM SELESAI', style: titleStyle(22)),
                  Text('Posisi ${l.lastPosition} - $msg',
                      style: bodyStyle, textAlign: TextAlign.center),
                  Text('Bonus +${leagueSeasonCoins(l.lastPosition)} koin',
                      style: bodyStyle.copyWith(fontSize: 12)),
                  const SizedBox(height: 10),
                  PixelButton(
                      label: 'MUSIM BARU', width: 180, onTap: () => n.closeLeagueSeason()),
                ],
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
