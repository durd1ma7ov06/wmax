import 'package:flutter/material.dart';
import 'widgets/wmax_3d_icon.dart';
import 'package:flutter/services.dart';
import 'app_mode.dart';
import 'models/models.dart';
import 'services/session_service.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/watch_runtime_screen.dart';
import 'screens/health_device_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appMode = resolveAppMode(
    defined: const String.fromEnvironment('WMAX_APP_MODE'),
    flavor: appFlavor,
  );
  final isWatchMode = appMode == 'watch';

  await SystemChrome.setEnabledSystemUIMode(
    isWatchMode ? SystemUiMode.immersiveSticky : SystemUiMode.manual,
    overlays: isWatchMode ? [] : [SystemUiOverlay.top],
  );

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  final isUzbek = await SessionService.isUzbek();
  final loggedIn = await SessionService.isLoggedIn();
  runApp(
    WmaxApp(
      initialIsUzbek: isUzbek,
      initialLoggedIn: loggedIn,
      appMode: appMode,
    ),
  );
}

class WmaxApp extends StatefulWidget {
  final bool initialIsUzbek;
  final bool initialLoggedIn;
  final String appMode;

  const WmaxApp({
    super.key,
    this.initialIsUzbek = true,
    this.initialLoggedIn = false,
    this.appMode = 'phone',
  });

  @override
  State<WmaxApp> createState() => _WmaxAppState();
}

class _WmaxAppState extends State<WmaxApp> {
  late bool isUzbek;

  @override
  void initState() {
    super.initState();
    isUzbek = widget.initialIsUzbek;
  }

  void toggleLanguage() async {
    final next = !isUzbek;
    setState(() => isUzbek = next);
    await SessionService.setIsUzbek(next);
  }

  void setLanguage(bool uz) async {
    if (isUzbek == uz) return;
    setState(() => isUzbek = uz);
    await SessionService.setIsUzbek(uz);
  }

  @override
  Widget build(BuildContext context) {
    final isWatchMode = widget.appMode == 'watch';
    final isHealthDeviceMode = widget.appMode == 'health';
    return MaterialApp(
      title: isWatchMode
          ? 'WMAX Watch'
          : isHealthDeviceMode
          ? 'WMAX Health Device'
          : 'WMAX Caregiver — Bemor Parvarishi',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: isWatchMode
            ? const Color(0xFF020617)
            : const Color(0xFFF8FAFC),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0284C7),
          primary: const Color(0xFF0284C7),
          surface: Colors.white,
        ),
        fontFamily: 'Roboto',
      ),
      home: isWatchMode
          ? WatchRuntimeScreen(isUzbek: isUzbek)
          : isHealthDeviceMode
          ? HealthDeviceScreen(isUzbek: isUzbek)
          : WmaxRootFlow(
              isUzbek: isUzbek,
              onToggleLang: toggleLanguage,
              onSelectLang: setLanguage,
              initialLoggedIn: widget.initialLoggedIn,
            ),
    );
  }
}

/// Root State Flow
class WmaxRootFlow extends StatefulWidget {
  final bool isUzbek;
  final VoidCallback onToggleLang;
  final ValueChanged<bool> onSelectLang;
  final bool initialLoggedIn;

  const WmaxRootFlow({
    super.key,
    required this.isUzbek,
    required this.onToggleLang,
    required this.onSelectLang,
    required this.initialLoggedIn,
  });

  @override
  State<WmaxRootFlow> createState() => _WmaxRootFlowState();
}

enum AppFlowState { splash, login, mainApp }

class _WmaxRootFlowState extends State<WmaxRootFlow> {
  AppFlowState _flowState = AppFlowState.splash;
  List<PatientSummary> _loadedPatients = [];

  @override
  void initState() {
    super.initState();
    _checkInitialAuth();
  }

  void _checkInitialAuth() async {
    await Future.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;

    if (widget.initialLoggedIn) {
      final patients = await SessionService.getSavedPatients();
      if (mounted) {
        setState(() {
          _loadedPatients = patients;
          _flowState = AppFlowState.mainApp;
        });
      }
    } else {
      setState(() {
        _flowState = AppFlowState.login;
      });
    }
  }

  void _onLoginSuccess(List<PatientSummary> patients) {
    setState(() {
      _loadedPatients = patients;
      _flowState = AppFlowState.mainApp;
    });
  }

  void _onLogout() async {
    await SessionService.clearSession();
    if (mounted) {
      setState(() {
        _loadedPatients = [];
        _flowState = AppFlowState.login;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_flowState) {
      case AppFlowState.splash:
        return SplashScreen(isUzbek: widget.isUzbek);
      case AppFlowState.login:
        return CaregiverLoginScreen(
          isUzbek: widget.isUzbek,
          onToggleLang: widget.onToggleLang,
          onSelectLang: widget.onSelectLang,
          onLoginSuccess: _onLoginSuccess,
        );
      case AppFlowState.mainApp:
        return CaregiverMainDashboard(
          isUzbek: widget.isUzbek,
          initialPatients: _loadedPatients,
          onToggleLang: widget.onToggleLang,
          onSelectLang: widget.onSelectLang,
          onLogout: _onLogout,
        );
    }
  }
}

/// Splash Screen
class SplashScreen extends StatelessWidget {
  final bool isUzbek;

  const SplashScreen({super.key, required this.isUzbek});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.4),
                ),
              ),
              child: const Wmax3DIcon.tile(
                Icons.favorite_rounded,
                color: Color(0xFF38BDF8),
                size: 52,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'WMAX',
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isUzbek
                  ? 'Bemor Parvarishi va Monitoring'
                  : 'Уход и Мониторинг Пациентов',
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF94A3B8),
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 32),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFF38BDF8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
