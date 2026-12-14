import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/classifier.dart';
import 'services/disease_repo.dart';
import 'services/voice_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    Classifier.instance.load(),
    DiseaseRepo.instance.load(),
    VoiceService.instance.init(),
  ]);
  runApp(const KrishokerBondhuApp());
}

class KrishokerBondhuApp extends StatelessWidget {
  const KrishokerBondhuApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32));
    return MaterialApp(
      title: 'কৃষকের বন্ধু',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        appBarTheme: AppBarTheme(backgroundColor: scheme.primary, foregroundColor: scheme.onPrimary),
      ),
      // সব লেখা ১০% বড় (কৃষকদের পড়ার সুবিধার জন্য)
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.1)),
        child: child!,
      ),
      home: const HomeScreen(),
    );
  }
}
