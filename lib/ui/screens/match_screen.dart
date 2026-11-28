import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/audio_service.dart';
import '../../config/characters.dart';
import '../../game/atlas.dart';
import '../../game/controllers.dart';
import '../../game/sim.dart';
import '../../game/takra_game.dart';
import '../../state/profile.dart';
import '../widgets/controls.dart';
import '../widgets/pixel.dart';

class MatchArgs {
  MatchArgs({
    required this.mode,
    required this.oppId,
    required this.ai,
    this.wave = 1,
    this.endlessTotal = 0,
    this.p1Id,
    this.p2Id,
  });
  final String? p1Id; // khusus friendly
  final String? p2Id;
  final String mode; // match | endless | training | cup | league | friendly
  final String oppId;
  final AiProfile ai;
  final int wave;
  final int endlessTotal;
}

class MatchScreen extends ConsumerStatefulWidget {
  const MatchScreen({super.key, required this.args});
  final MatchArgs args;
  @override
  ConsumerState<MatchScreen> createState() => _MatchState();
}

class _MatchState extends ConsumerState<MatchScreen> with WidgetsBindingObserver {
  TakraGame? game;
  MatchSim? sim;
  final PlayerInput input = PlayerInput();
  final PlayerInput input2 = PlayerInput(); // pemain 2 (friendly)
  String? error;
  bool paused = false;
  bool finished = false;
  MatchReward? reward;
  bool recorded = false;
  bool ultDown = false;
  bool counterDown = false;
  bool leftDown = false;
  bool rightDown = false;
  late CharacterDef me;
  late CharacterDef opp;
  Timer? _drillTimer;
  int _bgmToken = 0;
  bool drillsOpen = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setup();
  }

  Future<void> _setup() async {
    try {
      final roster = await ref.read(rosterProvider.future);
      final p = ref.read(profileProvider);
      final a = widget.args;
      final friendly = a.mode == 'friendly';
      me = roster.byId(friendly ? (a.p1Id ?? p.selected) : p.selected);
      opp = roster.byId(friendly ? (a.p2Id ?? a.oppId) : a.oppId);
      final ls = await CharSprites.load(me.id);
      final rs = await CharSprites.load(opp.id);
      final cfg = a.mode == 'training'
          ? const MatchConfig(training: true, label: 'Training')
          : (a.mode == 'endless'
              ? MatchConfig(
                  durationSec: 75, targetPoints: 5, label: 'Endless', handFault: p.handFault)
              : MatchConfig(
                  durationSec: p.durationSec, label: 'Match', handFault: p.handFault));
      final profile = (a.mode == 'endless' || a.mode == 'cup' || a.mode == 'league')
          ? a.ai.scaled(a.wave)
          : a.ai;
      // Friendly: kedua pemain memakai stat dasar (adil, PRD §14.3).
      final left = Fighter(
          0, me, friendly ? List<int>.from(me.base) : p.currentStats(me), ls.data);
      final right = Fighter(1, opp, List<int>.from(opp.base), rs.data);
      final s = MatchSim(
        left: left,
        right: right,
        cfg: cfg,
        leftSrc: input,
        rightSrc: friendly
            ? input2
            : AiController(profile, seed: DateTime.now().millisecond + 1),
        seed: DateTime.now().microsecondsSinceEpoch & 0xffff,
      );
      final g = TakraGame(
        sim: s,
        leftSprites: ls,
        rightSprites: rs,
        stadium: p.stadium,
        shakeScale: p.shake,
        leftName: me.name,
        rightName: opp.name,
        onMatchFinished: _onFinished,
        onSimEvent: Audio.onSimEvent,
        lowVfx: p.lowVfx,
      );
      if (!mounted) return;
      setState(() {
        sim = s;
        game = g;
      });
      _bgmToken = Audio.startBgm();
      ref.read(profileProvider.notifier).logEvent('match_started');
      if (a.mode == 'training') {
        _drillTimer = Timer.periodic(
            const Duration(milliseconds: 300), (_) => mounted ? setState(() {}) : null);
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _drillTimer?.cancel();
    sim?.pause();
    game?.pauseEngine();
    Audio.stopBgm(_bgmToken);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!paused) Audio.resumeBgm();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      Audio.pauseBgm();
      if (!paused && !finished && sim != null) _setPause(true);
    }
  }

  MatchRecord _record() {
    final s = sim!;
    final won = s.winner == 0;
    return MatchRecord(
      mode: widget.args.mode,
      charId: me.id,
      oppId: opp.id,
      scoreFor: s.scores[0],
      scoreAgainst: s.scores[1],
      won: won,
      stats: s.left.ms,
      wave: widget.args.wave,
    );
  }

  Future<void> _onFinished() async {
    if (recorded || !mounted) return;
    recorded = true;
    if (widget.args.mode == 'friendly') {
      // Friendly tidak memengaruhi progression/ranking (PRD §14.3).
      if (!mounted) return;
      setState(() => finished = true);
      return;
    }
    final rec = _record();
    final n = ref.read(profileProvider.notifier);
    final r = await n.recordMatch(rec);
    if (widget.args.mode == 'cup') {
      final roster = await ref.read(rosterProvider.future);
      await n.reportCupResult(rec.won, roster.list);
    }
    if (widget.args.mode == 'league') {
      final roster = await ref.read(rosterProvider.future);
      await n.reportLeagueResult(rec.won, roster.list);
    }
    if (widget.args.mode == 'endless') {
      final total = widget.args.endlessTotal + rec.scoreFor * 10 + (rec.won ? 100 : 0);
      await n.recordEndless(total);
    }
    if (!mounted) return;
    setState(() {
      reward = r;
      finished = true;
    });
  }

  Future<void> _exitTraining() async {
    if (!recorded) {
      recorded = true;
      await ref.read(profileProvider.notifier).recordMatch(_record());
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _setPause(bool v) {
    final s = sim;
    if (s == null) return;
    if (v) {
      s.pause();
      Audio.pauseBgm();
      input.clear();
      input2.clear();
      leftDown = rightDown = false;
    } else {
      s.resume();
      Audio.resumeBgm();
    }
    setState(() => paused = v);
  }

  Future<void> _next({required bool nextWave}) async {
    final a = widget.args;
    final roster = await ref.read(rosterProvider.future);
    final others = roster.list.where((c) => c.id != me.id).toList()..shuffle();
    if (!mounted) return;
    if (a.mode == 'friendly') {
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => MatchScreen(
            args: MatchArgs(
                mode: 'friendly', oppId: a.oppId, ai: a.ai, p1Id: a.p1Id, p2Id: a.p2Id)),
      ));
      return;
    }
    final total = a.endlessTotal + (sim!.scores[0] * 10) + (sim!.winner == 0 ? 100 : 0);
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => MatchScreen(
        args: MatchArgs(
          mode: a.mode,
          oppId: others.first.id,
          ai: a.ai,
          wave: nextWave ? a.wave + 1 : 1,
          endlessTotal: nextWave ? total : 0,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Scaffold(body: Center(child: Text('Gagal memuat: $error')));
    }
    final g = game;
    if (g == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final scale = ref.watch(profileProvider).buttonScale;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(child: GameWidget<TakraGame>(game: g)),
        _controls(g, scale),
        if (widget.args.mode == 'training' && !finished) _drillPanel(),
        if (paused) _pauseOverlay(),
        if (finished) _resultOverlay(),
      ]),
    );
  }

  // ------------------------------------------------------------- controls

  Widget _hold(Widget child, void Function(bool) onChange) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onChange(true),
      onPointerUp: (_) => onChange(false),
      onPointerCancel: (_) => onChange(false),
      child: child,
    );
  }

  Widget _tap(Widget child, VoidCallback onDown, [void Function(bool)? state]) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        onDown();
        state?.call(true);
      },
      onPointerUp: (_) => state?.call(false),
      onPointerCancel: (_) => state?.call(false),
      child: child,
    );
  }

  Widget _padButton(String label, bool pressed, double w, double h) {
    return NinePatch(
      asset: 'takraball/ui/ui_button_secondary_9slice.png',
      cellW: 48,
      cellH: 24,
      inset: 4,
      index: pressed ? 1 : 0,
      scale: 3,
      child: SizedBox(
        width: w,
        height: h,
        child: Center(
            child: Text(label,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20))),
      ),
    );
  }

  Widget _controls(TakraGame g, double k) {
    if (finished || paused) return const SizedBox.shrink();
    if (widget.args.mode == 'friendly') {
      return SafeArea(
        child: Stack(children: [
          TwoPlayerPad(p1: input, p2: input2),
          Positioned(
            left: 0,
            right: 0,
            bottom: 70,
            child: Center(
              child: GestureDetector(
                onTap: () => _setPause(true),
                child: const SpriteCell(
                    asset: 'takraball/ui/ui_pause_button.png',
                    cellW: 24,
                    cellH: 24,
                    index: 0,
                    width: 44,
                    height: 44),
              ),
            ),
          ),
        ]),
      );
    }
    final joystick = ref.watch(profileProvider).controlStyle == 'joystick';
    return SafeArea(
      child: Stack(children: [
        // D-pad
        if (joystick)
          Positioned(left: 16, bottom: 16, child: JoystickPad(input: input, size: 170 * k))
        else
        Positioned(
          left: 16,
          bottom: 16,
          child: Row(children: [
            _hold(_padButton('◀', leftDown, 84 * k, 84 * k), (v) {
              input.holdLeft = v;
              setState(() => leftDown = v);
            }),
            SizedBox(width: 12 * k),
            _hold(_padButton('▶', rightDown, 84 * k, 84 * k), (v) {
              input.holdRight = v;
              setState(() => rightDown = v);
            }),
          ]),
        ),
        // Kick (B) & Jump (A)
        Positioned(
          right: 16,
          bottom: 16,
          child: _tap(
            NinePatch(
              asset: 'takraball/ui/ui_button_primary_9slice.png',
              cellW: 48,
              cellH: 24,
              inset: 4,
              scale: 3,
              child: SizedBox(
                  width: 110 * k,
                  height: 84 * k,
                  child: const Center(
                      child: Text('KICK',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 20)))),
            ),
            input.pressKick,
          ),
        ),
        Positioned(
          right: 16 + 124 * k,
          bottom: 16 + 30 * k,
          child: _tap(_padButton('JUMP', false, 96 * k, 72 * k), input.pressJump),
        ),
        // Ultimate (C) & Counter (D)
        Positioned(
          right: 16 + 8 * k,
          bottom: 16 + 100 * k,
          child: ValueListenableBuilder<UiSnapshot>(
            valueListenable: g.hud,
            builder: (_, u, __) {
              final idx = ultDown || u.ultArmed ? 3 : (u.ultReady ? 2 : (u.ultPct > 0 ? 1 : 0));
              final btn = _tap(
                SpriteCell(
                    asset: 'takraball/ui/ui_ult_button.png',
                    cellW: 48,
                    cellH: 48,
                    index: idx,
                    width: 76 * k,
                    height: 76 * k),
                input.pressUlt,
                (v) => setState(() => ultDown = v),
              );
              if (!u.ultArmed) return btn;
              // Mode Ultimate aktif: bingkai emas + label.
              return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                btn,
                IgnorePointer(
                  child: Container(
                    width: 80 * k,
                    height: 80 * k,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFFFD54A), width: 3),
                    ),
                  ),
                ),
                Positioned(
                  top: -14 * k,
                  child: IgnorePointer(
                    child: Text('AKTIF',
                        style: TextStyle(
                            color: const Color(0xFFFFD54A),
                            fontSize: 12 * k,
                            fontWeight: FontWeight.w900)),
                  ),
                ),
              ]);
            },
          ),
        ),
        Positioned(
          right: 16 + 100 * k,
          bottom: 16 + 108 * k,
          child: ValueListenableBuilder<UiSnapshot>(
            valueListenable: g.hud,
            builder: (_, u, __) {
              final idx = counterDown ? 2 : (u.counterPrompt ? 1 : 0);
              return _tap(
                SpriteCell(
                    asset: 'takraball/ui/ui_counter_button.png',
                    cellW: 40,
                    cellH: 40,
                    index: idx,
                    width: 68 * k,
                    height: 68 * k),
                input.pressCounter,
                (v) => setState(() => counterDown = v),
              );
            },
          ),
        ),
        // Pause
        Positioned(
          left: 0,
          right: 0,
          bottom: 12,
          child: Center(
            child: GestureDetector(
              onTap: () => _setPause(true),
              child: const SpriteCell(
                  asset: 'takraball/ui/ui_pause_button.png',
                  cellW: 24,
                  cellH: 24,
                  index: 0,
                  width: 44,
                  height: 44),
            ),
          ),
        ),
      ]),
    );
  }

  // ------------------------------------------------------------- overlays

  /// Drill Training terpandu (PRD §14.1): daftar latihan + progres langsung.
  Widget _drillPanel() {
    final st = sim!.left.ms;
    final drills = <List<Object>>[
      ['Jump', st.jumps, 5],
      ['Kick legal', st.kicks, 5],
      ['Receive', st.receives, 3],
      ['Counter (Good/Perfect)', st.goodCounters + st.perfectCounters, 1],
      ['Ultimate', st.ultimates, 1],
    ];
    final done = drills.where((d) => (d[1] as int) >= (d[2] as int)).length;
    return Positioned(
      left: 8,
      top: 56,
      child: SafeArea(
        child: GestureDetector(
          onTap: () => setState(() => drillsOpen = !drillsOpen),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
                color: Colors.black54, border: Border.all(color: kGold, width: 1)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('DRILL $done/${drills.length} ${drillsOpen ? '-' : '+'}',
                  style: bodyStyle.copyWith(fontSize: 11, color: kGold)),
              if (drillsOpen)
                for (final d in drills)
                  Text(
                      '${(d[1] as int) >= (d[2] as int) ? '[x]' : '[ ]'} ${d[0]} ${(d[1] as int).clamp(0, d[2] as int)}/${d[2]}',
                      style: bodyStyle.copyWith(fontSize: 11)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _pauseOverlay() {
    final training = widget.args.mode == 'training';
    return Container(
      color: Colors.black54,
      child: Center(
        child: SizedBox(
          width: 320,
          child: PanelBox(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('PAUSE', style: titleStyle(28)),
              const SizedBox(height: 12),
              PixelButton(label: 'LANJUT', onTap: () => _setPause(false)),
              if (training) ...[
                const SizedBox(height: 8),
                PixelButton(
                    label: 'ISI ENERGY',
                    primary: false,
                    onTap: () {
                      sim!.debugFillEnergy(0);
                      _setPause(false);
                    }),
                const SizedBox(height: 8),
                PixelButton(label: 'SELESAI', primary: false, onTap: _exitTraining),
              ] else ...[
                if (widget.args.mode != 'cup' && widget.args.mode != 'league') ...[
                  const SizedBox(height: 8),
                  PixelButton(
                      label: 'ULANG',
                      primary: false,
                      onTap: () => _next(nextWave: false)),
                ],
                const SizedBox(height: 8),
                PixelButton(
                    label: 'KELUAR',
                    primary: false,
                    onTap: () => Navigator.of(context).pop()),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  Widget _resultOverlay() {
    final s = sim!;
    final a = widget.args;
    final won = s.winner == 0;
    final draw = s.winner == -1;
    final st = s.left.ms;
    final endless = a.mode == 'endless';
    final friendly = a.mode == 'friendly';
    final title = draw
        ? 'SERI'
        : (friendly ? (won ? 'P1 MENANG!' : 'P2 MENANG!') : (won ? 'MENANG!' : 'KALAH'));
    return Container(
      color: Colors.black54,
      child: Center(
        child: SizedBox(
          width: 440,
          child: PanelBox(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: titleStyle(34)),
              Text('${s.scores[0]} - ${s.scores[1]}', style: titleStyle(26)),
              if (endless) Text('Wave ${a.wave}', style: bodyStyle),
              const SizedBox(height: 8),
              if (!friendly)
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon16(kIconCoin, size: 22),
                const SizedBox(width: 6),
                Text('+${reward?.coins ?? 0} koin', style: bodyStyle),
              ]),
              const SizedBox(height: 6),
              Text(
                  'Sentuhan ${st.legalTouches} • Counter ${st.goodCounters}G/${st.perfectCounters}P • Ultimate ${st.ultimates} • Rally ${st.longestRally}',
                  style: bodyStyle.copyWith(fontSize: 12),
                  textAlign: TextAlign.center),
              if ((reward?.eventPoints ?? 0) > 0)
                Text('+${reward!.eventPoints} poin event',
                    style: bodyStyle.copyWith(fontSize: 12)),
              if ((reward?.completed ?? []).isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('Misi selesai: ${reward!.completed.join(', ')}',
                    style: bodyStyle.copyWith(fontSize: 12, color: kGold),
                    textAlign: TextAlign.center),
              ],
              const SizedBox(height: 12),
              if (a.mode == 'cup' || a.mode == 'league')
                PixelButton(
                    label: a.mode == 'cup' ? 'KE BRACKET' : 'KE LIGA',
                    onTap: () => Navigator.of(context).pop())
              else if (endless && won)
                PixelButton(label: 'WAVE BERIKUTNYA', onTap: () => _next(nextWave: true))
              else
                PixelButton(
                    label: endless ? 'COBA LAGI' : 'REMATCH',
                    onTap: () => _next(nextWave: false)),
              const SizedBox(height: 8),
              if (a.mode != 'cup' && a.mode != 'league')
              PixelButton(
                  label: 'HOME',
                  primary: false,
                  onTap: () => Navigator.of(context).popUntil((r) => r.isFirst)),
            ]),
          ),
        ),
      ),
    );
  }
}
