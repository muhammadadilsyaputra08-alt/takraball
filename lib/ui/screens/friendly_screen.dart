import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../game/controllers.dart';
import '../../state/profile.dart';
import '../widgets/pixel.dart';
import 'match_screen.dart';

/// Friendly lokal 2 pemain di satu perangkat (PRD §14.3). Stat dasar kedua sisi,
/// tidak memberi reward/progress agar tidak memengaruhi ekonomi.
class FriendlyScreen extends ConsumerStatefulWidget {
  const FriendlyScreen({super.key});
  @override
  ConsumerState<FriendlyScreen> createState() => _FriendlyState();
}

class _FriendlyState extends ConsumerState<FriendlyScreen> {
  String? p1;
  String? p2;

  @override
  Widget build(BuildContext context) {
    final roster = ref.watch(rosterProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: Text('FRIENDLY 2 PEMAIN', style: titleStyle(22)), backgroundColor: kBg),
      body: roster == null
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                Expanded(
                  child: Row(children: [
                    Expanded(child: _picker('PEMAIN 1 (kiri)', roster.list.map((c) => c.id).toList(), p1,
                        (v) => setState(() => p1 = v), roster)),
                    const SizedBox(width: 12),
                    Expanded(child: _picker('PEMAIN 2 (kanan)', roster.list.map((c) => c.id).toList(), p2,
                        (v) => setState(() => p2 = v), roster)),
                  ]),
                ),
                const SizedBox(height: 8),
                PixelButton(
                  label: 'MULAI',
                  enabled: p1 != null && p2 != null,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => MatchScreen(
                      args: MatchArgs(
                          mode: 'friendly',
                          oppId: p2!,
                          ai: AiProfile.balanced,
                          p1Id: p1,
                          p2Id: p2),
                    ),
                  )),
                ),
              ]),
            ),
    );
  }

  Widget _picker(String title, List<String> ids, String? sel, void Function(String) on, dynamic roster) {
    return PanelBox(
      padding: const EdgeInsets.all(8),
      child: Column(children: [
        Text(title, style: titleStyle(14)),
        Expanded(
          child: GridView.count(
            crossAxisCount: 4,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (final id in ids)
                GestureDetector(
                  onTap: () => on(id),
                  child: Container(
                    decoration: BoxDecoration(
                        border: Border.all(
                            color: id == sel ? kGold : const Color(0xFF3A3470),
                            width: id == sel ? 3 : 1)),
                    child: Portrait(id, size: 48),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}
