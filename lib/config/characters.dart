import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

const List<String> attrNames = ['Power', 'Speed', 'Jump', 'Control', 'Skill'];

double clampD(double v, double lo, double hi) =>
    v < lo ? lo : (v > hi ? hi : v);

class CharacterDef {
  CharacterDef({
    required this.id,
    required this.name,
    required this.country,
    required this.code,
    required this.archetype,
    required this.ultimate,
    required this.counter,
    required this.auraColor,
    required this.ultimateStyle,
    required this.base,
    required this.cap,
    required this.price,
    required this.tier,
    required this.unlock,
  });

  final String id;
  final String name;
  final String country;
  final String code;
  final String archetype;
  final String ultimate;
  final String counter;
  final int auraColor; // 0xFFRRGGBB
  final String ultimateStyle;
  final List<int> base; // P / S / J / C / SP
  final List<int> cap;
  final int price;
  final double tier;
  final String unlock; // starter | shop | mission

  factory CharacterDef.fromJson(Map<String, dynamic> j) {
    final hex = (j['auraColor'] as String).replaceAll('#', '');
    return CharacterDef(
      id: j['id'] as String,
      name: j['name'] as String,
      country: j['country'] as String,
      code: j['code'] as String,
      archetype: j['archetype'] as String,
      ultimate: j['ultimate'] as String,
      counter: j['counter'] as String,
      auraColor: int.parse('FF$hex', radix: 16),
      ultimateStyle: j['ultimateStyle'] as String,
      base: (j['base'] as List).map((e) => (e as num).toInt()).toList(),
      cap: (j['cap'] as List).map((e) => (e as num).toInt()).toList(),
      price: (j['price'] as num).toInt(),
      tier: (j['tier'] as num).toDouble(),
      unlock: j['unlock'] as String,
    );
  }

  String get portraitAsset => 'takraball/characters/$id/${id}_portrait.png';

  /// PRD §8.4: 100 * (1 + floor(level/5)) * (1 + tier).
  /// [stepsDone] = jumlah upgrade yang sudah dilakukan pada atribut itu.
  int upgradeCost(int stepsDone) =>
      (100 * (1 + (stepsDone ~/ 5)) * (1 + tier)).round();
}

class Roster {
  Roster(this.list);
  final List<CharacterDef> list;

  CharacterDef byId(String id) =>
      list.firstWhere((c) => c.id == id, orElse: () => list.first);

  static Roster? _cache;

  static Future<Roster> load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString('assets/config/characters.json');
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final list = (j['characters'] as List)
        .map((e) => CharacterDef.fromJson(e as Map<String, dynamic>))
        .toList();
    _cache = Roster(list);
    return _cache!;
  }

  /// Untuk unit test tanpa asset bundle.
  static void debugSet(Roster r) => _cache = r;
}
