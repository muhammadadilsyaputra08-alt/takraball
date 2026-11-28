import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../audio/audio_service.dart';
import '../../state/profile.dart';
import '../widgets/pixel.dart';
import 'home.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});
  @override
  ConsumerState<SplashScreen> createState() => _SplashState();
}

class _SplashState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await ref.read(profileProvider.notifier).load();
    await Audio.init();
    await ref.read(rosterProvider.future);
    await UiImages.preload();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomeScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('TAKRABALL', style: titleStyle(48)),
            const SizedBox(height: 8),
            const Text('Skill wins the rally', style: bodyStyle),
            const SizedBox(height: 24),
            const SizedBox(
                width: 32, height: 32, child: CircularProgressIndicator(color: kGold)),
          ],
        ),
      ),
    );
  }
}
