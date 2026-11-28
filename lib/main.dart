import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ui/screens/splash.dart';
import 'ui/widgets/pixel.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const ProviderScope(child: TakraBallApp()));
}

class TakraBallApp extends StatelessWidget {
  const TakraBallApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TakraBall',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.dark(primary: kGold, surface: kBg),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}
