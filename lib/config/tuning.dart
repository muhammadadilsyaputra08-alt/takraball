/// Semua parameter fisika & gameplay baseline (PRD §9, §12). Disimpan di satu
/// tempat agar mudah dituning (PRD §19.4 config-driven).
class Tuning {
  Tuning._();

  // Skala dunia: 1 m = 50 logical px, 1 art px = 2 logical px.
  static const double ppm = 50.0;
  static const double logicalW = 900.0;
  static const double logicalH = 400.0;
  static const double floorLogicalY = 344.0;

  // Kamera zoom-out: area terlihat dalam koordinat dunia (court = 0..900).
  // Menampilkan area mati kiri/kanan 150 px dan ruang udara 140 px di atas.
  static const double viewX = -150.0;
  static const double viewY = -140.0;
  static const double viewW = 1200.0;
  static const double viewH = 540.0;

  // Lapangan (meter).
  static const double courtW = 18.0;
  static const double netX = 9.0;
  static const double netH = 1.45;
  static const double netHalfW = 0.05;
  static const double wallOut = 0.3; // toleransi keluar lapangan

  // Waktu.
  static const double dt = 1.0 / 60.0;
  static const double maxFrameDelta = 0.05;

  // Bola.
  static const double gravity = 9.8;
  static const double ballR = 0.11;
  static const double ballRest = 0.78;
  static const double ballDamp = 0.03;
  static const double ballMaxSpeed = 22.0;

  // Pemain.
  static const double playerGravity = 19.6;
  static const double maxRunSpeed = 5.5;
  static const double groundAcc = 28.0;
  static const double airAcc = 12.0;
  static const double baseJump = 8.2;
  static const double coyote = 0.09;
  static const double inputBuffer = 0.12;
  static const double baseKickSpeed = 13.0;
  static const double baseControlError = 1.0;

  // Kontak.
  static const double contactCooldown = 0.12;
  static const double reachAssist = 0.18;

  // Energy (PRD §9.1).
  static const double energyMax = 100.0;
  static const double rallyEnergyCap = 35.0;

  // Attack state & counter (PRD §9.4-9.6).
  static const double attackSpeed = 8.0;
  static const double counterRange = 2.2;
  static const double counterWindow = 0.45;
  static const double counterReach = 0.95;
  static const double perfectWindow = 0.07;
  static const double goodWindow = 0.18;

  // Match.
  static const double readyTime = 0.9;
  static const double pointPauseTime = 1.6;
  static const int defaultDuration = 75;
}
