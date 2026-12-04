import 'package:flutter/material.dart';

import 'home_screen.dart';

/// Deliberately plain Material theme: the platform code is the lesson, the UI is not.
class PlatformCodeLabApp extends StatelessWidget {
  const PlatformCodeLabApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Platform Code Lab',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B6E4F)),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
