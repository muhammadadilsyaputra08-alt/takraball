import 'package:flame_audio/flame_audio.dart';

import '../game/sim.dart';

/// Audio SFX + BGM (aset di assets/audio). Semua pemanggilan aman: bila audio
/// gagal diinisialisasi (mis. emulator tanpa audio), game tetap berjalan.
class Audio {
  Audio._();

  static double sfxVolume = 0.8;
  static double musicVolume = 0.5;
  static bool _ready = false;
  static bool _bgmOn = false; // BGM sedang/akan diputar
  static int _owner = 0; // token pemilik BGM (hindari stop BGM milik layar baru)
  static final Map<String, int> _last = {};
  static final Map<String, AudioPool> _pools = {};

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
      // Pool pemutar SFX: pemutar dipakai ulang (tanpa membuat AudioPlayer baru
      // tiap bunyi -> bebas lag/leak).
      for (final n in _sfx) {
        try {
          _pools[n] = await FlameAudio.createPool('sfx/$n.wav',
              minPlayers: 1, maxPlayers: n == 'contact' || n == 'kick' ? 4 : 2);
        } catch (_) {}
      }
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

  static Future<void> _play(String name, double vol) async {
    try {
      final pool = _pools[name];
      if (pool != null) {
        await pool.start(volume: vol);
      } else {
        await FlameAudio.play('sfx/$name.wav', volume: vol);
      }
    } catch (_) {}
  }

  /// Putar SFX; [minGapMs] mencegah spam suara identik dalam waktu singkat.
  static void sfx(String name, {double gain = 1.0, int minGapMs = 45}) {
    if (!_ready || sfxVolume <= 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (_last[name] ?? 0) < minGapMs) return;
    _last[name] = now;
    _play(name, (sfxVolume * gain).clamp(0.0, 1.0));
  }

  /// Mulai BGM; kembalikan token pemilik. Hanya pemilik terakhir yang boleh
  /// menghentikan lewat [stopBgm].
  static int startBgm() {
    final id = ++_owner;
    if (!_ready || musicVolume <= 0) return id;
    if (_bgmOn) return id; // sudah berjalan / sedang dimulai
    _bgmOn = true;
    () async {
      try {
        await FlameAudio.bgm.play('bgm_match.mp3', volume: musicVolume);
        // Layar keluar saat BGM masih dimuat -> hentikan segera.
        if (!_bgmOn) await FlameAudio.bgm.stop();
      } catch (_) {
        _bgmOn = false;
      }
    }();
    return id;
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

  static Future<void> stopBgm([int? token]) async {
    if (token != null && token != _owner) return; // BGM sudah milik layar lain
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
      case EvKind.ultimateArm:
        if (e.side == 0) sfx('energy_full', minGapMs: 300);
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
