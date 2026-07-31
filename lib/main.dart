import 'dart:async';

import 'package:flutter/material.dart';

import 'screens/app_shell.dart';
import 'services/printer_manager.dart';
import 'theme/keystones_theme.dart';
import 'theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final manager = PrinterManager();
  final themeController = await ThemeController.load();
  await manager.initialize();
  runApp(KeystonesApp(manager: manager, themeController: themeController));
}

class KeystonesApp extends StatelessWidget {
  const KeystonesApp({
    super.key,
    required this.manager,
    required this.themeController,
  });

  final PrinterManager manager;
  final ThemeController themeController;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: themeController,
      builder: (context, _) => MaterialApp(
        title: 'KeystonesOS',
        debugShowCheckedModeBanner: false,
        theme: KeystonesTheme.dark(
          themeController.accentColor,
          themeController.backgroundColor,
        ),
        home: _StartupSplash(
          manager: manager,
          themeController: themeController,
        ),
      ),
    );
  }
}

class _StartupSplash extends StatefulWidget {
  const _StartupSplash({
    required this.manager,
    required this.themeController,
  });

  final PrinterManager manager;
  final ThemeController themeController;

  @override
  State<_StartupSplash> createState() => _StartupSplashState();
}

class _StartupSplashState extends State<_StartupSplash> {
  Timer? _timer;
  bool _showApp = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _showApp = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showApp) {
      return AppShell(
        manager: widget.manager,
        themeController: widget.themeController,
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0B111A),
      body: Center(
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/branding/keystonesos_icon.png',
                width: 250,
                height: 250,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 22),
              const Text(
                'KeystonesOS',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Klipper printer control',
                style: TextStyle(
                  color: Color(0xFF68C7FF),
                  fontSize: 14,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
