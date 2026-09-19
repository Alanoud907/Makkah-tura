import 'package:flutter/material.dart';

import 'screens/splash/splash_screen.dart';

void main() {
  runApp(const MakkahTuraApp());
}

class MakkahTuraApp extends StatelessWidget {
  const MakkahTuraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'مكة تُرى',
      theme: ThemeData(useMaterial3: true, fontFamily: 'Arial'),
      home: const SplashScreen(),
    );
  }
}
