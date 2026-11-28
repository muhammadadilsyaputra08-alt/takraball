import 'package:flame_audio/flame_audio.dart';

import '../game/sim.dart';

/// Audio SFX + BGM (aset di assets/audio). Semua pemanggilan aman: bila audio
/// gagal diinisialisasi (mis. emulator tanpa audio), game tetap berjalan.
class Audio {
  Audio._();

  static double sfxVolume = 0.8;
  static double musicVolume = 0.5;
  static bool _ready = false;
  static bool _bgmOn = false;
  static final Map<String, int> _last = {};

  static const List<String> _sfx = [
    'contact', 'kick', 'jump', 'landing', 'net', 'point', 'point_lose',
    'fault', 'counter_good', 'counter_perfect', 'ult_start', 'ult_hit',
    'energy_full', 'serve', 'whistle', 'match_win', 'match_lose',
    'ui_click', 'ui_claim',
  ];

  static Future<void> init() async {
    if (_ready) return;
    try {
      await FlameAudio.audioCache.loadAll([for (final s in _sfx) 'sfx/$s.wav']);
      await FlameAudio.bgm.initialize();
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  static void configure({double? sfx, double? music}) {
    if (sfx != null) sfxVolume = sfx.clamp(0.0, 1.0);
    if (music != null) {
      musicVolume = music.clamp(0.0, 1.0);
      if (_bgmOn) {
        try {
          FlameAudio.bgm.audioPlayer.setVolume(musicVolume);
        } catch (_) {}
      }
    }
  }

  static Future<void> _play(String file, double vol) async {
    try {
      await FlameAudio.play(file, volume: vol);
    } catch (_) {}
  }

  /// Putar SFX; [minGapMs] mencegah spam suara identik dalam waktu singkat.
  static void sfx(String name, {double gain = 1.0, int minGapMs = 45}) {
    if (!_ready || sfxVolume <= 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (_last[name] ?? 0) < minGapMs) return;
    _last[name] = now;
    _play('sfx/$name.wav', (sfxVolume * gain).clamp(0.0, 1.0));
  }

  static Future<void> startBgm() async {
    if (!_ready || musicVolume <= 0 || _bgmOn) return;
    try {
      await FlameAudio.bgm.play('bgm_match.mp3', volume: musicVolume);
      _bgmOn = true;
    } catch (_) {}
  }

  static Future<void> pauseBgm() async {
    if (!_bgmOn) return;
    try {
      await FlameAudio.bgm.pause();
    } catch (_) {}
  }

  static Future<void> resumeBgm() async {
    if (!_bgmOn) return;
    try {
      await FlameAudio.bgm.resume();
    } catch (_) {}
  }

  static Future<void> stopBgm() async {
    if (!_bgmOn) return;
    _bgmOn = false;
    try {
      await FlameAudio.bgm.stop();
    } catch (_) {}
  }

  /// Dihubungkan ke TakraGame.onSimEvent.
  static void onSimEvent(SimEvent e) {
    switch (e.kind) {
      case EvKind.contact:
        if (e.tag == 'kick') {
          sfx('kick');
        } else if (e.tag == 'passive') {
          sfx('contact');
        }
      case EvKind.serveHit:
        sfx('serve');
      case EvKind.jump:
        if (e.side == 0) sfx('jump', gain: 0.7);
      case EvKind.landing:
        if (e.side == 0) sfx('landing', gain: 0.6);
      case EvKind.netHit:
        sfx('net', minGapMs: 120);
      case EvKind.point:
        sfx(e.side == 0 ? 'point' : 'point_lose', minGapMs: 300);
      case EvKind.fault:
        sfx('fault', minGapMs: 300);
      case EvKind.counterGood:
        sfx('counter_good');
      case EvKind.counterPerfect:
        sfx('counter_perfect');
      case EvKind.ultimateStart:
        sfx('ult_start', minGapMs: 300);
      case EvKind.ultimateHit:
        sfx('ult_hit', minGapMs: 200);
      case EvKind.energyFull:
        if (e.side == 0) sfx('energy_full', minGapMs: 300);
      case EvKind.suddenDeath:
        sfx('whistle', minGapMs: 500);
      case EvKind.matchEnd:
        sfx(e.side == 0 ? 'match_win' : 'match_lose', minGapMs: 1000);
      default:
        break;
    }
  }
}
