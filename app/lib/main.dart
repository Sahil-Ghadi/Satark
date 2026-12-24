import 'package:material_ui/material_ui.dart';

import 'dart:math' as math;

import 'satark/controller.dart';
import 'satark/home.dart';
import 'satark/localizations.dart';
import 'satark/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = SatarkController();
  await controller.load();
  runApp(SatarkApp(controller: controller));
}

class SatarkApp extends StatelessWidget {
  final SatarkController controller;
  const SatarkApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: controller,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          title: 'Satark',
          debugShowCheckedModeBanner: false,
          locale: Locale(controller.language),
          supportedLocales: const [Locale('hi'), Locale('mr'), Locale('en')],
          localizationsDelegates: const [
            SatarkMaterialDelegate(),
            SatarkWidgetsDelegate(),
            SatarkCupertinoDelegate(),
          ],
          theme: ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor: canvas,
            colorScheme: ColorScheme.fromSeed(
              seedColor: ink,
              primary: ink,
              surface: canvas,
            ),
            appBarTheme: const AppBarTheme(
              backgroundColor: canvas,
              foregroundColor: ink,
              centerTitle: false,
              elevation: 0,
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 54),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
              ),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 50),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.all(16),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            navigationBarTheme: const NavigationBarThemeData(
              backgroundColor: Colors.white,
              indicatorColor: Color(0xFFE0E8D8),
            ),
          ),
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                textScaler: TextScaler.linear(
                  math.max(
                    media.textScaler.scale(1),
                    controller.largeText ? 1.2 : 1,
                  ),
                ),
              ),
              child: child!,
            );
          },
          home: const SatarkShell(),
        ),
      ),
    );
  }
}
