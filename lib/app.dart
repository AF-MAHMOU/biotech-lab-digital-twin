import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/constants/app_colors.dart';
import 'core/constants/app_text.dart';
import 'state/auth/auth_provider.dart';
import 'state/devices/device_provider.dart';
import 'services/app_error_handler.dart';
import 'services/theme_service.dart';
import 'ui/screens/splash_screen.dart';

class BiotechLabApp extends StatelessWidget {
  final bool firebaseReady;
  final String? bootstrapError;

  const BiotechLabApp({
    super.key,
    this.firebaseReady = true,
    this.bootstrapError,
  });

  @override
  Widget build(BuildContext context) {
    if (!firebaseReady) {
      return MaterialApp(
        title: AppText.appName,
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: AppColors.background,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 64, color: AppColors.error),
                  const SizedBox(height: 16),
                  const Text(
                    'Missing Firebase Configuration',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Run the app with required --dart-define Firebase values.',
                    style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                  if (bootstrapError != null && bootstrapError!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      bootstrapError!,
                      style: const TextStyle(fontSize: 12, color: AppColors.error),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) {
          final authProvider = AuthProvider();
          // Initialize error handler with auth provider
          AppErrorHandler().initialize(authProvider);
          // Initialize auth provider (sets up Firebase auth listener and auto-login)
          Future.microtask(() => authProvider.initialize());
          return authProvider;
        }),
        ChangeNotifierProxyProvider<AuthProvider, DeviceProvider>(
          create: (_) => DeviceProvider(organizationId: null),
          update: (_, authProvider, previous) {
            final orgId = authProvider.activeOrgId;
            previous ??= DeviceProvider(organizationId: orgId);
            previous.updateOrganizationId(orgId);
            previous.setAuthProvider(authProvider); // Set AuthProvider reference for alert filtering
            return previous;
          },
        ),
        ChangeNotifierProvider(create: (_) => ThemeService()),
      ],
      child: Consumer2<AuthProvider, ThemeService>(
        builder: (context, authProvider, themeService, child) {
          // Listen to authentication state changes and restart DeviceProvider services
          WidgetsBinding.instance.addPostFrameCallback((_) {
            final deviceProvider = Provider.of<DeviceProvider>(context, listen: false);
            if (authProvider.isAuthenticated && authProvider.hasActiveOrganization) {
              // Update organizationId before restarting services
              deviceProvider.updateOrganizationId(authProvider.activeOrgId);
              deviceProvider.restartServices();
            } else {
              deviceProvider.stopServices();
            }
          });
          
          return MaterialApp(
        title: AppText.appName,
        themeMode: themeService.themeMode,
        theme: ThemeData(
          // Clinical Tech Theme
          primarySwatch: MaterialColor(0xFF1976D2, {
            50: const Color(0xFFE3F2FD),
            100: const Color(0xFFBBDEFB),
            200: const Color(0xFF90CAF9),
            300: const Color(0xFF64B5F6),
            400: const Color(0xFF42A5F5),
            500: const Color(0xFF1976D2),
            600: const Color(0xFF1565C0),
            700: const Color(0xFF0D47A1),
            800: const Color(0xFF0A3D91),
            900: const Color(0xFF002171),
          }),
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.primary,
            brightness: Brightness.light,
            primary: AppColors.primary,
            secondary: AppColors.secondary,
            surface: AppColors.surface,
            background: AppColors.background,
            error: AppColors.error,
          ),
          scaffoldBackgroundColor: AppColors.background,
          appBarTheme: const AppBarTheme(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 2,
            centerTitle: true,
            titleTextStyle: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
          cardTheme: CardThemeData(
            elevation: 2,
            color: AppColors.cardBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.all(8),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              elevation: 2,
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: AppColors.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.primary, width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.error),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          dividerTheme: const DividerThemeData(
            color: AppColors.divider,
            thickness: 1,
          ),
          chipTheme: ChipThemeData(
            backgroundColor: AppColors.surface,
            selectedColor: AppColors.primary,
            labelStyle: const TextStyle(color: AppColors.textPrimary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        ),
        darkTheme: ThemeData(
          // Dark Theme
          primarySwatch: MaterialColor(0xFF1976D2, {
            50: const Color(0xFFE3F2FD),
            100: const Color(0xFFBBDEFB),
            200: const Color(0xFF90CAF9),
            300: const Color(0xFF64B5F6),
            400: const Color(0xFF42A5F5),
            500: const Color(0xFF1976D2),
            600: const Color(0xFF1565C0),
            700: const Color(0xFF0D47A1),
            800: const Color(0xFF0A3D91),
            900: const Color(0xFF002171),
          }),
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.primary,
            brightness: Brightness.dark,
            primary: AppColors.primaryLight,
            secondary: AppColors.secondaryLight,
            surface: AppColors.darkSurface,
            background: AppColors.darkBackground,
            error: AppColors.error,
          ),
          scaffoldBackgroundColor: AppColors.darkBackground,
          appBarTheme: const AppBarTheme(
            backgroundColor: AppColors.darkSurface,
            foregroundColor: AppColors.darkTextPrimary,
            elevation: 2,
            centerTitle: true,
            titleTextStyle: TextStyle(
              color: AppColors.darkTextPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
          cardTheme: CardThemeData(
            elevation: 2,
            color: AppColors.darkCardBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.all(8),
          ),
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              elevation: 2,
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primaryLight,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: AppColors.darkSurface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.darkBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.darkBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.primaryLight, width: 2),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppColors.error),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            labelStyle: const TextStyle(color: AppColors.darkTextSecondary),
            hintStyle: const TextStyle(color: AppColors.darkTextHint),
          ),
          dividerTheme: const DividerThemeData(
            color: AppColors.darkDivider,
            thickness: 1,
          ),
          chipTheme: ChipThemeData(
            backgroundColor: AppColors.darkSurface,
            selectedColor: AppColors.primary,
            labelStyle: const TextStyle(color: AppColors.darkTextPrimary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          textTheme: const TextTheme(
            bodyLarge: TextStyle(color: AppColors.darkTextPrimary),
            bodyMedium: TextStyle(color: AppColors.darkTextPrimary),
            bodySmall: TextStyle(color: AppColors.darkTextSecondary),
            titleLarge: TextStyle(color: AppColors.darkTextPrimary),
            titleMedium: TextStyle(color: AppColors.darkTextPrimary),
            titleSmall: TextStyle(color: AppColors.darkTextPrimary),
          ),
        ),
        home: const SplashScreen(),
        debugShowCheckedModeBanner: false,
      );
        },
      ),
    );
  }
}
