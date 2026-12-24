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
    final baseScheme = ColorScheme.fromSeed(
      seedColor: brand,
      primary: brand,
      onPrimary: Colors.white,
      surface: surface,
      onSurface: ink,
      error: dangerFg,
      outline: borderStrong,
      outlineVariant: borderSubtle,
    );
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
            colorScheme: baseScheme,
            dividerTheme: const DividerThemeData(
              color: borderSubtle,
              thickness: 1,
              space: 1,
            ),
            appBarTheme: const AppBarTheme(
              backgroundColor: surface,
              foregroundColor: ink,
              surfaceTintColor: Colors.transparent,
              centerTitle: false,
              elevation: 0,
              scrolledUnderElevation: 0,
              shape: Border(bottom: BorderSide(color: borderSubtle)),
              titleTextStyle: TextStyle(
                color: ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: brand,
                foregroundColor: Colors.white,
                disabledBackgroundColor: borderSubtle,
                disabledForegroundColor: subtleText,
                elevation: 0,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                ),
              ),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                foregroundColor: ink,
                backgroundColor: surface,
                side: const BorderSide(color: borderStrong),
                minimumSize: const Size(48, 46),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: brand,
                minimumSize: const Size(44, 42),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                textStyle: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: surfaceSubtle,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              labelStyle: const TextStyle(color: muted, fontSize: 14),
              floatingLabelStyle: const TextStyle(
                color: brand,
                fontWeight: FontWeight.w600,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: borderSubtle),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: brand, width: 1.5),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: borderSubtle),
              ),
            ),
            navigationBarTheme: NavigationBarThemeData(
              backgroundColor: surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              height: 68,
              indicatorColor: brandSoft,
              iconTheme: WidgetStateProperty.resolveWith(
                (states) => IconThemeData(
                  color: states.contains(WidgetState.selected) ? brand : muted,
                  size: 22,
                ),
              ),
              labelTextStyle: WidgetStateProperty.resolveWith(
                (states) => TextStyle(
                  color: states.contains(WidgetState.selected) ? brand : muted,
                  fontSize: 12,
                  fontWeight: states.contains(WidgetState.selected)
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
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
