# TakraBall (Flutter + Flame)

Game arcade sepak takraw 1v1 offline, berdasarkan PRD v1.2 + asset pack `tb_pixel_v1`.

## Build di GitHub
1. Push folder ini ke repo GitHub (branch `main`).
2. Tab **Actions → Build Android** (otomatis jalan saat push, atau *Run workflow*).
3. Unduh artifact `takraball-apk` (APK siap install) / `takraball-aab`.
Folder `android/` dibuat otomatis oleh CI (`flutter create`) pada run pertama.

## Lokal
```
flutter create --platforms=android --org com.takraball --project-name takraball .
flutter pub get && flutter run
```

## Arsitektur
- `lib/game/sim.dart` – simulasi fixed-timestep 60 Hz (aturan, touch limit, energy, ultimate, counter).
- `lib/game/controllers.dart` – input buffer + 6 profil AI.
- `lib/game/takra_game.dart` – renderer Flame (nearest-neighbour, skala integer 2x).
- `lib/state/profile.dart` – Riverpod: koin, upgrade, misi, save lokal.
- `assets/config/characters.json` – stat/hard cap 11 karakter (PRD §10).

## Deviasi dari PRD (disengaja)
- Fisika bola/pemain memakai integrator kustom (bukan Forge2D) agar deterministik & mudah di-test; parameter PRD §12 dipakai.
- Save memakai shared_preferences (JSON ber-schema + backup), bukan Isar.
- Cup knockout offline 4/8 peserta (`data/cup.dart`, `cup_screen.dart`); 16 peserta butuh roster >11.
- Local League (4 divisi, round-robin, promosi/degradasi), Friendly 2 pemain satu perangkat,
  Country Tournament (pilih negara di Cup), Joystick, VFX rendah, telemetri lokal.
- Belum ada (butuh sumber daya eksternal): voice line (pengisi suara + review penutur),
  online friendly/ranked/season/cloud sync (butuh server), iklan rewarded (butuh SDK + kebijakan),
  Cup 16 peserta (roster baru), colorway/skin kosmetik (butuh art baru).
- Audio: `lib/audio/audio_service.dart` (flame_audio). SFX/BGM dibuat prosedural oleh
  `tools/gen_audio.py` (aset orisinal, placeholder kualitas prototipe; ganti bila ada sound designer).
- Hand fault: opsional di Pengaturan (default mati) karena belum divalidasi playtest.
- Drill Training: panel checklist langsung di mode Training.
- Ditambahkan (sesi lanjutan): Weekly Event offline (`data/progression.dart`, seed deterministik,
  reward track, grace 24 jam), Character Mastery (§15.6), layar Event & Profil/Statistik,
  save schema 2 (migrasi dari v1), anti clock-abuse (`lastSeenMs`). Belum dikompilasi/dijalankan —
  verifikasi lewat CI (`flutter analyze` + `flutter test`).
- Angka ekonomi/AI/fisika = baseline, perlu playtest (PRD §27.3).

## Perubahan v8
- Ultimate = mode **armed**: tekan ULT saat energi penuh → mode aktif (aura + tombol berbingkai emas). Sentuhan bola
  berikutnya (badan/tendangan, jangkauan ekstra) otomatis jadi Ultimate selama bola belum menyentuh lantai. Energi baru
  terpakai saat Ultimate keluar; mode dibatalkan (energi tetap) bila poin berakhir.
- Kamera zoom-out (`Tuning.viewX/viewY/viewW/viewH`): area mati kiri/kanan + ruang udara terlihat; penanda bola muncul
  di tepi atas saat bola melambung keluar layar. HUD menempel di atas layar.
- Aset arena lebar: `python tools/gen_court_wide.py` menghasilkan `back_wide`, `crowd_wide_f0/1`, `floor_wide`
  (600x270 art px; langit+awan/bintang, mirror stands, lantai run-off, bangku & cooler). Sisa layar (rasio berbeda)
  diisi mirror latar, tanpa letterbox kosong.
