import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../game/controllers.dart';
import '../../state/profile.dart';
import '../widgets/pixel.dart';
import 'characters.dart';
import 'cup_screen.dart';
import 'friendly_screen.dart';
import 'league_screen.dart';
import 'event_screen.dart';
import 'profile_screen.dart';
import 'match_screen.dart';
import 'missions.dart';

class CoinBadge extends ConsumerWidget {
  const CoinBadge({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coins = ref.watch(profileProvider).coins;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const Icon16(kIconCoin, size: 28),
      const SizedBox(width: 6),
      Text('$coins', style: titleStyle(22)),
    ]);
  }
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _go(BuildContext c, Widget w) =>
      Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => w));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('TAKRABALL', style: titleStyle(44)),
                  const Text('Arcade Sepak Takraw', style: bodyStyle),
                  const SizedBox(height: 16),
                  Row(children: [
                    Portrait(p.selected, size: 96),
                    const SizedBox(width: 12),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.selected.toUpperCase(), style: titleStyle(20)),
                      const SizedBox(height: 6),
                      const CoinBadge(),
                      const SizedBox(height: 6),
                      Text('Best Endless: ${p.bestEndless}', style: bodyStyle),
                    ]),
                  ]),
                ],
              ),
            ),
            SingleChildScrollView(
              child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PixelButton(label: 'MAIN', onTap: () => _go(context, const ModeScreen())),
                const SizedBox(height: 10),
                PixelButton(
                    label: 'KARAKTER & SHOP',
                    primary: false,
                    onTap: () => _go(context, const CharacterScreen())),
                const SizedBox(height: 10),
                PixelButton(
                    label: 'MISI',
                    primary: false,
                    onTap: () => _go(context, const MissionScreen())),
                const SizedBox(height: 10),
                PixelButton(
                    label: 'PENGATURAN',
                    primary: false,
                    onTap: () => _go(context, const SettingsScreen())),
                const SizedBox(height: 10),
                PixelButton(
                    label: 'EVENT MINGGUAN',
                    primary: false,
                    onTap: () => _go(context, const EventScreen())),
                const SizedBox(height: 10),
                PixelButton(
                    label: 'PROFIL',
                    primary: false,
                    onTap: () => _go(context, const ProfileScreen())),
              ],
            )),
          ]),
        ),
      ),
    );
  }
}

Future<void> showTutorial(BuildContext context, WidgetRef ref) async {
  const steps = <List<String>>[
    ['GERAK', 'Tahan tombol ◀ ▶ untuk bergerak. Dekati bola.'],
    ['JUMP', 'Tombol JUMP melompat. Berguna untuk bola tinggi / header.'],
    ['KICK', 'Tekan KICK saat bola dekat. Sistem memilih tendangan rendah/tengah/header. Tahan arah maju = lebih dalam, mundur = drop shot. Maks 3 sentuhan per sisi!'],
    ['COUNTER', 'Saat bola cepat menyerang, ring muncul. Tekan tombol COUNTER saat ring penuh: Good/Perfect.'],
    ['ULTIMATE', 'Isi Energy sampai 100 lewat sentuhan, serangan, dan counter. Tekan ULT untuk serangan khusus.'],
  ];
  var i = 0;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Dialog(
        backgroundColor: Colors.transparent,
        child: SizedBox(
          width: 420,
          child: PanelBox(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${i + 1}/${steps.length}  ${steps[i][0]}', style: titleStyle(22)),
              const SizedBox(height: 10),
              Text(steps[i][1], style: bodyStyle, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              PixelButton(
                label: i == steps.length - 1 ? 'MULAI' : 'LANJUT',
                width: 160,
                onTap: () {
                  if (i == steps.length - 1) {
                    Navigator.of(ctx).pop();
                  } else {
                    setS(() => i++);
                  }
                },
              ),
            ]),
          ),
        ),
      ),
    ),
  );
  await ref.read(profileProvider.notifier).finishTutorial();
}

class ModeScreen extends ConsumerStatefulWidget {
  const ModeScreen({super.key});
  @override
  ConsumerState<ModeScreen> createState() => _ModeState();
}

class _ModeState extends ConsumerState<ModeScreen> {
  AiProfile ai = AiProfile.balanced;

  Future<void> _start(String mode) async {
    final p = ref.read(profileProvider);
    ref.read(profileProvider.notifier).logEvent('mode_selected');
    if (!p.tutorialDone) await showTutorial(context, ref);
    if (!mounted) return;
    final roster = await ref.read(rosterProvider.future);
    final others = roster.list.where((c) => c.id != p.selected).toList();
    others.shuffle();
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MatchScreen(
        args: MatchArgs(
          mode: mode,
          oppId: others.first.id,
          ai: ai,
          wave: 1,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text('PILIH MODE', style: titleStyle(22)),
          backgroundColor: kBg,
          actions: const [Padding(padding: EdgeInsets.only(right: 16), child: CoinBadge())]),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Expanded(
            child: PanelBox(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('AI (Training & Match)', style: titleStyle(16)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final a in AiProfile.all)
                    ChoiceChip(
                      label: Text(a.label),
                      selected: ai.id == a.id,
                      onSelected: (_) => setState(() => ai = a),
                    ),
                ]),
              ]),
            ),
          ),
          const SizedBox(width: 16),
          SingleChildScrollView(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            PixelButton(label: 'MATCH vs AI', onTap: () => _start('match')),
            const SizedBox(height: 10),
            PixelButton(label: 'ENDLESS', primary: false, onTap: () => _start('endless')),
            const SizedBox(height: 10),
            PixelButton(
                label: 'CUP',
                primary: false,
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => CupScreen(ai: ai)))),
            const SizedBox(height: 10),
            PixelButton(label: 'TRAINING', primary: false, onTap: () => _start('training')),
            const SizedBox(height: 10),
            const SizedBox(height: 10),
            PixelButton(
                label: 'LEAGUE',
                primary: false,
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => LeagueScreen(ai: ai)))),
            const SizedBox(height: 10),
            PixelButton(
                label: 'FRIENDLY 2P',
                primary: false,
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const FriendlyScreen()))),
            const SizedBox(height: 10),
            PixelButton(
                label: 'TUTORIAL',
                primary: false,
                onTap: () => showTutorial(context, ref)),
          ])),
        ]),
      ),
    );
  }
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider);
    final n = ref.read(profileProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text('PENGATURAN', style: titleStyle(22)), backgroundColor: kBg),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Intensitas screen shake (0 = mati)', style: bodyStyle),
        Slider(
            value: p.shake,
            min: 0,
            max: 1,
            divisions: 4,
            onChanged: (v) => n.setSettings(shake: v)),
        const Text('Ukuran tombol kontrol', style: bodyStyle),
        Slider(
            value: p.buttonScale,
            min: 0.8,
            max: 1.3,
            divisions: 5,
            onChanged: (v) => n.setSettings(buttonScale: v)),
        const Text('Volume efek suara', style: bodyStyle),
        Slider(
            value: p.sfxVolume,
            min: 0,
            max: 1,
            divisions: 10,
            onChanged: (v) => n.setSettings(sfxVolume: v)),
        const Text('Volume musik', style: bodyStyle),
        Slider(
            value: p.musicVolume,
            min: 0,
            max: 1,
            divisions: 10,
            onChanged: (v) => n.setSettings(musicVolume: v)),
        const Text('Kontrol gerak', style: bodyStyle),
        Wrap(spacing: 8, children: [
          ChoiceChip(
              label: const Text('D-Pad'),
              selected: p.controlStyle == 'dpad',
              onSelected: (_) => n.setSettings(controlStyle: 'dpad')),
          ChoiceChip(
              label: const Text('Joystick'),
              selected: p.controlStyle == 'joystick',
              onSelected: (_) => n.setSettings(controlStyle: 'joystick')),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('VFX kualitas rendah (perangkat lemah)', style: bodyStyle),
          value: p.lowVfx,
          onChanged: (v) => n.setSettings(lowVfx: v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Aturan tangan/lengan (hand fault)', style: bodyStyle),
          subtitle: const Text(
              'Bola kena lengan = poin lawan. Tidak berlaku di Training.',
              style: TextStyle(fontSize: 12, color: Colors.white70)),
          value: p.handFault,
          onChanged: (v) => n.setSettings(handFault: v),
        ),
        const Text('Durasi match', style: bodyStyle),
        Wrap(spacing: 8, children: [
          for (final d in [60, 75, 90])
            ChoiceChip(
                label: Text('$d dtk'),
                selected: p.durationSec == d,
                onSelected: (_) => n.setSettings(durationSec: d)),
        ]),
        const SizedBox(height: 12),
        const Text('Stadion (kosmetik)', style: bodyStyle),
        Wrap(spacing: 8, children: [
          for (final s in ['day', 'dusk', 'night'])
            ChoiceChip(
                label: Text(s),
                selected: p.stadium == s,
                onSelected: (_) => n.setSettings(stadium: s)),
        ]),
        const SizedBox(height: 16),
        Text('Match dimainkan: ${p.matchesPlayed}   Menang: ${p.wins}', style: bodyStyle),
      ]),
    );
  }
}
