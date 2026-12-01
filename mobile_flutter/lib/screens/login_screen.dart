import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/api_service.dart';
import '../models/models.dart';
import '../widgets/wmax_3d_icon.dart';

const _ink = Color(0xFF142343);
const _muted = Color(0xFF64748B);
const _blue = Color(0xFF2864EE);
const _line = Color(0xFFE5EBF4);

class CaregiverLoginScreen extends StatefulWidget {
  final bool isUzbek;
  final VoidCallback onToggleLang;
  final ValueChanged<bool>? onSelectLang;
  final ValueChanged<List<PatientSummary>> onLoginSuccess;

  const CaregiverLoginScreen({
    super.key,
    required this.isUzbek,
    required this.onToggleLang,
    this.onSelectLang,
    required this.onLoginSuccess,
  });

  @override
  State<CaregiverLoginScreen> createState() => _CaregiverLoginScreenState();
}

class _CaregiverLoginScreenState extends State<CaregiverLoginScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _pinController = TextEditingController();
  final _passwordController = TextEditingController();
  final _secretFocus = FocusNode();
  String _role = 'relative';
  bool _isLoading = false;
  bool _showSecret = false;
  String? _error;
  bool _buttonPressed = false;
  bool _motionEnabled = false;
  late final AnimationController _entrance;
  late final AnimationController _ambient;
  late final AnimationController _feedback;

  Duration get _transition => Duration(milliseconds: _motionEnabled ? 300 : 0);

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _ambient = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    );
    _feedback = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motionEnabled = !MediaQuery.disableAnimationsOf(context);
    if (_motionEnabled && TickerMode.of(context)) {
      if (!_ambient.isAnimating) _ambient.repeat();
      if (_entrance.value < 1) _entrance.forward();
    } else {
      _ambient.stop();
      _entrance.value = 1;
      _feedback.stop();
      _feedback.value = 0;
    }
  }

  Widget _reveal(Widget child, int order) {
    if (!_motionEnabled) return child;
    final progress = _entrance.drive(
      CurveTween(
        curve: Interval(
          order * 0.12,
          0.65 + order * 0.1,
          curve: Curves.easeOutCubic,
        ),
      ),
    );
    return FadeTransition(
      key: ValueKey('login-reveal-$order'),
      opacity: progress,
      child: SlideTransition(
        position: progress.drive(
          Tween(begin: const Offset(0, 0.045), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }

  Widget _cardMotion() => _reveal(
    AnimatedBuilder(
      animation: _feedback,
      child: _loginCard(),
      builder: (context, child) => Transform.translate(
        offset: Offset(
          _motionEnabled
              ? math.sin(_feedback.value * math.pi * 6) *
                    (1 - _feedback.value) *
                    7
              : 0,
          0,
        ),
        child: child,
      ),
    ),
    2,
  );

  static const String _fullMask = '__ ___ __ __';

  String _getRemainingMask(String currentText) {
    if (currentText.isEmpty) {
      return '90 123 45 67';
    }
    if (currentText.length >= _fullMask.length) {
      return '';
    }
    return _fullMask.substring(currentText.length);
  }

  void _shake() {
    if (_motionEnabled) _feedback.forward(from: 0);
  }

  bool get _uz => widget.isUzbek;
  bool get _doctor => _role == 'doctor';
  Color get _activeThemeColor =>
      _doctor ? const Color(0xFF0D9488) : const Color(0xFF2563EB);
  Color get _activeThemeColorSecondary =>
      _doctor ? const Color(0xFF10B981) : const Color(0xFF3B82F6);
  String _t(String uz, String ru) => _uz ? uz : ru;

  @override
  void dispose() {
    _entrance.dispose();
    _ambient.dispose();
    _feedback.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    _passwordController.dispose();
    _secretFocus.dispose();
    super.dispose();
  }

  void _selectRole(String role) {
    if (_isLoading || role == _role) return;
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() {
      _role = role;
      _showSecret = false;
      _error = null;
    });
    final phone = _phoneController.text;
    _formKey.currentState?.reset();
    _phoneController.text = phone;
    _pinController.clear();
    _passwordController.clear();
  }

  Future<void> _submitLogin() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      _shake();
      return;
    }
    HapticFeedback.mediumImpact();
    FocusScope.of(context).unfocus();
    final phoneDigits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    final phone = '+998$phoneDigits';
    final role = _role;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = role == 'doctor'
          ? await ApiService.loginClinician(
              phone: phone,
              password: _passwordController.text,
            )
          : await ApiService.loginRelative(
              phone: phone,
              pin: _pinController.text,
            );
      if (!mounted) return;
      TextInput.finishAutofillContext();
      widget.onLoginSuccess(res.patients);
    } catch (error) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
      _shake();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeColor = _activeThemeColor;
    final themeColorSec = _activeThemeColorSecondary;

    return Scaffold(
      backgroundColor: _doctor
          ? const Color(0xFFF0FDF8)
          : const Color(0xFFF3F7FD),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Dynamic animated base background gradient
          AnimatedContainer(
            duration: Duration(milliseconds: _motionEnabled ? 600 : 0),
            curve: Curves.easeInOutCubic,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: _doctor
                    ? const [
                        Color(0xFFE4F7F2),
                        Color(0xFFF5FCF9),
                        Color(0xFFE8F6F1),
                      ]
                    : const [
                        Color(0xFFE8F1FD),
                        Color(0xFFF8FAFD),
                        Color(0xFFEDF4FF),
                      ],
              ),
            ),
          ),

          // 2. Dynamic glowing blur orbs:
          // Top-left ambient orb
          AnimatedPositioned(
            key: const ValueKey('login-top-orb'),
            duration: Duration(milliseconds: _motionEnabled ? 650 : 0),
            curve: Curves.easeInOutCubic,
            top: _doctor ? -20 : -70,
            left: _doctor ? -40 : -30,
            child: AnimatedContainer(
              duration: Duration(milliseconds: _motionEnabled ? 650 : 0),
              curve: Curves.easeInOutCubic,
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    themeColor.withValues(alpha: 0.38),
                    themeColorSec.withValues(alpha: 0.16),
                    themeColor.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),

          // Bottom-right ambient orb
          AnimatedPositioned(
            duration: Duration(milliseconds: _motionEnabled ? 650 : 0),
            curve: Curves.easeInOutCubic,
            bottom: _doctor ? -30 : 30,
            right: _doctor ? -30 : -60,
            child: AnimatedContainer(
              duration: Duration(milliseconds: _motionEnabled ? 650 : 0),
              curve: Curves.easeInOutCubic,
              width: 340,
              height: 340,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    themeColorSec.withValues(alpha: 0.32),
                    themeColor.withValues(alpha: 0.14),
                    themeColorSec.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),

          // Center orb directly behind the login card
          Center(
            child: AnimatedContainer(
              duration: Duration(milliseconds: _motionEnabled ? 650 : 0),
              curve: Curves.easeInOutCubic,
              width: 380,
              height: 520,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(220),
                gradient: RadialGradient(
                  colors: [
                    themeColor.withValues(alpha: 0.22),
                    themeColor.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),

          // 3. Frosted glass blur effect over the glowing orbs
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 55, sigmaY: 55),
              child: const SizedBox.expand(),
            ),
          ),

          // 4. Foreground Content
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final keyboardOpen =
                    MediaQuery.viewInsetsOf(context).bottom > 0;
                final showArtwork =
                    !keyboardOpen && constraints.maxHeight >= 620;
                final width = math.min(constraints.maxWidth - 32, 420.0);
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Center(
                    // The form always fits the available viewport, including
                    // compact screens and the area above the keyboard.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: width,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (showArtwork) ...[
                              _reveal(_intro(), 0),
                              const SizedBox(height: 16),
                            ],
                            _cardMotion(),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      IconButton(
        tooltip: _t('Yordam', 'Помощь'),
        onPressed: _isLoading ? null : _showHelp,
        icon: const Wmax3DIcon(
          Icons.help_outline_rounded,
          color: _muted,
          size: 22,
        ),
      ),
      Semantics(
        label: _t('Ilova tili', 'Язык приложения'),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: _isLoading
                ? null
                : () {
                    final nextUz = !_uz;
                    if (widget.onSelectLang != null) {
                      widget.onSelectLang!(nextUz);
                    } else {
                      widget.onToggleLang();
                    }
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.90),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Color(0xFF2864EE),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _uz ? 'UZ' : 'RU',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.swap_horiz_rounded,
                    size: 14,
                    color: Color(0xFF64748B),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _intro() => SizedBox(
    height: 154,
    child: Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        // Dynamic 3D ground drop shadow that reacts to levitation height and width
        Positioned(
          bottom: 10,
          child: AnimatedBuilder(
            animation: _ambient,
            builder: (context, _) {
              double y = 0.0;
              double widthFactor = 1.0;
              if (_motionEnabled) {
                final t = _ambient.value;
                if (t < 0.35) {
                  y = 22.0 * Curves.easeOutCubic.transform(t / 0.35);
                  widthFactor = 1.0 + 0.16 * (t / 0.35);
                } else if (t < 0.72) {
                  final p = (t - 0.35) / 0.37;
                  y = 22.0 + math.sin(p * math.pi) * 6.0;
                  widthFactor = 1.16 + math.sin(p * math.pi) * 0.42;
                } else {
                  final p = (t - 0.72) / 0.28;
                  if (p < 0.55) {
                    final p1 = p / 0.55;
                    y = 22.0 * (1.0 - Curves.easeInQuad.transform(p1));
                    widthFactor = 1.0 + 0.22 * math.sin(p1 * math.pi);
                  } else {
                    y = 0.0;
                    widthFactor = 1.0;
                  }
                }
              }
              final elevation = (y / 28.0).clamp(0.0, 1.0);
              final shadowW = (96.0 * widthFactor) * (1.0 - elevation * 0.25);
              final shadowH = 18.0 * (1.0 - elevation * 0.32);
              final shadowOpacity = (0.24 - elevation * 0.14).clamp(0.06, 0.24);

              return Container(
                width: shadowW,
                height: shadowH,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(
                    Radius.elliptical(shadowW / 2, shadowH / 2),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(
                        0xFF1E293B,
                      ).withValues(alpha: shadowOpacity),
                      blurRadius: 10 + elevation * 12,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              );
            },
          ),
        ),

        // Glowing ambient halo
        AnimatedBuilder(
          animation: _ambient,
          builder: (context, _) {
            final t = _motionEnabled ? _ambient.value : 0.5;
            final breathe = _motionEnabled
                ? math.sin(t * math.pi * 2) * 8
                : 0.0;
            return Container(
              width: 140 + breathe,
              height: 140 + breathe,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: _doctor
                      ? const [Color(0xFFCCFBF1), Color(0x00CCFBF1)]
                      : const [Color(0xFFDDEAFF), Color(0x00DDEAFF)],
                ),
              ),
            );
          },
        ),

        // The Volumetric 3D Wide Ceramic Heart with 3D Precession + Horizontal Expansion
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _ambient,
            builder: (context, child) {
              double translateY = 0.0;
              double spinY = 0.0;
              double tiltX = 0.0;
              double tiltZ = 0.0;
              double scaleX = 1.15; // Wide by default!
              double scaleY = 1.00;
              double badgeOrbitP = 0.0;

              if (_motionEnabled) {
                final t = _ambient.value;

                if (t < 0.35) {
                  // Phase 1: Float upward smoothly and start width expansion (0.0 -> 0.35)
                  final p = Curves.easeOutCubic.transform(t / 0.35);
                  translateY = -22.0 * p;
                  tiltX = 0.14 * p;
                  tiltZ = -0.05 * p;
                  scaleX = 1.15 + 0.15 * p;
                  scaleY = 1.00 + 0.03 * p;
                  badgeOrbitP = p * 0.15;
                } else if (t < 0.72) {
                  // Phase 2: Peak hover, dramatic width expansion and rich 3D precession (0.35 -> 0.72)
                  final p = (t - 0.35) / 0.37;
                  final spinP = Curves.easeInOutCubic.transform(p);
                  translateY = -22.0 - math.sin(p * math.pi) * 6.0;

                  // 3D Yaw pirouette (turns elegantly from left to right, never collapsing)
                  spinY = math.sin(p * math.pi * 2) * 0.45;

                  // 3D pitch forward showing deep ceramic top curvature and studio sheen
                  tiltX = 0.14 * (1.0 - p) + math.sin(p * math.pi) * 0.28;
                  tiltZ = -0.05 * (1.0 - p) + math.sin(p * math.pi) * 0.10;

                  // Massive volumetric width expansion: swells up to 1.70x horizontally!
                  final widenSin = math.sin(p * math.pi);
                  scaleX = 1.30 + widenSin * 0.40;
                  scaleY = 1.02 + widenSin * 0.08;
                  badgeOrbitP = 0.15 + spinP * 0.85;
                } else {
                  // Phase 3: Soft landing and squash-stretch settle (0.72 -> 1.0)
                  final p = (t - 0.72) / 0.28;
                  if (p < 0.55) {
                    final p1 = p / 0.55;
                    translateY = -22.0 * (1.0 - Curves.easeInQuad.transform(p1));
                    final squash = math.sin(p1 * math.pi);
                    scaleX = 1.15 + 0.22 * squash; // squashes wide on impact!
                    scaleY = 1.00 - 0.10 * squash;
                  } else {
                    final p2 = (p - 0.55) / 0.45;
                    translateY = 0.0;
                    final rebound = math.sin(p2 * math.pi) * (1.0 - p2);
                    scaleX = 1.15 - 0.05 * rebound;
                    scaleY = 1.00 + 0.04 * rebound;
                  }
                  spinY = 0.0;
                  tiltX = 0.0;
                  tiltZ = 0.0;
                  badgeOrbitP = 0.0;
                }
              }

              final heartTransform = Matrix4.identity()
                ..setEntry(3, 2, 0.0022)
                ..multiply(Matrix4.translationValues(0.0, translateY, 0.0))
                ..multiply(Matrix4.rotationX(tiltX))
                ..multiply(Matrix4.rotationY(spinY))
                ..multiply(Matrix4.rotationZ(tiltZ))
                ..multiply(Matrix4.diagonal3Values(scaleX, scaleY, 1.0));

              return Transform(
                key: const ValueKey('login-floating-heart'),
                alignment: Alignment.center,
                transform: heartTransform,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    Image.asset(
                      'assets/images/login-heart-3d.png',
                      width: 148,
                      excludeFromSemantics: true,
                    ),
                    _buildSatelliteBadge(badgeOrbitP),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _buildSatelliteBadge(double orbitProgress) {
    double orbitX = 0.0;
    double orbitY = 0.0;
    double badgeSpin = 0.0;
    double badgeScale = 1.0;

    if (orbitProgress > 0.0) {
      final angle = orbitProgress * 2 * math.pi;
      orbitX = -math.sin(angle) * 36.0;
      orbitY = (math.cos(angle) - 1.0) * 12.0;
      badgeSpin = angle;
      badgeScale = 1.0 + math.cos(angle) * 0.15;
    }

    final badgeMatrix = Matrix4.identity()
      ..multiply(Matrix4.translationValues(orbitX, orbitY, 0.0))
      ..multiply(Matrix4.rotationZ(badgeSpin))
      ..multiply(Matrix4.diagonal3Values(badgeScale, badgeScale, 1.0));

    return Positioned(
      top: 6,
      right: 10,
      child: Transform(
        alignment: Alignment.center,
        transform: badgeMatrix,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _doctor
                  ? const [Color(0xFF2DD4BF), Color(0xFF0D9488)]
                  : const [Color(0xFF60A5FA), Color(0xFF2563EB)],
            ),
            boxShadow: [
              BoxShadow(
                color: (_doctor
                        ? const Color(0xFF0D9488)
                        : const Color(0xFF2563EB))
                    .withValues(alpha: 0.45),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
              const BoxShadow(
                color: Color(0x66FFFFFF),
                blurRadius: 0,
                offset: Offset(0, 1),
              ),
            ],
            border: Border.all(
              color: Colors.white,
              width: 2.2,
            ),
          ),
          child: Center(
            child: Icon(
              _doctor ? Icons.add_rounded : Icons.watch_rounded,
              color: Colors.white,
              size: 19,
            ),
          ),
        ),
      ),
    );
  }

  Widget _loginCard() => Container(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Colors.white, Color(0xFFF9FAFE)],
      ),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: Colors.white, width: 2),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF1E3A8A).withValues(alpha: 0.08),
          blurRadius: 40,
          offset: const Offset(0, 16),
          spreadRadius: -4,
        ),
        BoxShadow(
          color: const Color(0xFF2864EE).withValues(alpha: 0.05),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _roleSegmentCard(
                  role: 'relative',
                  title: _t('Bemor va Oila', 'Пациент и Семья'),
                  subtitle: _t(
                    "O'z salomatligingiz va oila a'zolaringiz nazorati",
                    'Контроль своего здоровья и близких',
                  ),
                  icon: Icons.family_restroom_rounded,
                  color: const Color(0xFF2563EB),
                ),
                const SizedBox(width: 10),
                _roleSegmentCard(
                  role: 'doctor',
                  title: _t('Shifokor / Klinika', 'Врач / Клиника'),
                  subtitle: _t(
                    'Tibbiyot xodimlari va poliklinika',
                    'Медперсонал и поликлиника',
                  ),
                  icon: Icons.medical_services_rounded,
                  color: const Color(0xFF0D9488),
                ),
              ],
            ),
            const SizedBox(height: 22),
            _label(_t('Telefon raqamingiz', 'Номер телефона')),
            const SizedBox(height: 8),
            Stack(
              alignment: Alignment.centerLeft,
              children: [
                TextFormField(
                  key: const ValueKey('login-phone'),
                  controller: _phoneController,
                  enabled: !_isLoading,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  inputFormatters: [_UzPhoneFormatter()],
                  onFieldSubmitted: (_) => _secretFocus.requestFocus(),
                  onChanged: (_) => _clearError(),
                  validator: (value) {
                    final digits = value?.replaceAll(RegExp(r'\D'), '') ?? '';
                    return digits.length == 9
                        ? null
                        : _t(
                            '9 xonali telefon raqamini kiriting.',
                            'Введите 9 цифр номера телефона.',
                          );
                  },
                  style: const TextStyle(
                    fontSize: 16,
                    color: _ink,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                  decoration: _decoration('').copyWith(
                    prefixIcon: const Padding(
                      padding: EdgeInsets.only(left: 15, right: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '+998',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                          SizedBox(width: 12),
                          SizedBox(
                            height: 22,
                            child: VerticalDivider(
                              width: 1,
                              color: Color(0xFFD6DFEE),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _phoneController,
                      builder: (context, value, _) {
                        final text = value.text;
                        final remaining = _getRemainingMask(text);
                        if (remaining.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return InputDecorator(
                          decoration: _decoration('').copyWith(
                            prefixIcon: const Padding(
                              padding: EdgeInsets.only(left: 15, right: 12),
                              child: Opacity(
                                opacity: 0,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '+998',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.transparent,
                                      ),
                                    ),
                                    SizedBox(width: 12),
                                    SizedBox(
                                      height: 22,
                                      child: VerticalDivider(
                                        width: 1,
                                        color: Colors.transparent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            enabledBorder: const OutlineInputBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(14),
                              ),
                              borderSide: BorderSide(color: Colors.transparent),
                            ),
                            focusedBorder: const OutlineInputBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(14),
                              ),
                              borderSide: BorderSide(color: Colors.transparent),
                            ),
                            border: const OutlineInputBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(14),
                              ),
                              borderSide: BorderSide(color: Colors.transparent),
                            ),
                            fillColor: Colors.transparent,
                            filled: true,
                          ),
                          child: Text.rich(
                            TextSpan(
                              style: const TextStyle(
                                fontSize: 16,
                                color: _ink,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.5,
                              ),
                              children: [
                                TextSpan(
                                  text: text,
                                  style: const TextStyle(
                                    color: Colors.transparent,
                                  ),
                                ),
                                TextSpan(
                                  text: remaining,
                                  style: TextStyle(
                                    color: const Color(
                                      0xFF9AA8BC,
                                    ).withValues(alpha: 0.65),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _label(
              _doctor
                  ? _t('Parolingiz', 'Пароль')
                  : _t('PIN kodingiz', 'ПИН-код'),
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: ValueKey('login-secret-$_role'),
              controller: _doctor ? _passwordController : _pinController,
              focusNode: _secretFocus,
              enabled: !_isLoading,
              obscureText: !_showSecret,
              enableSuggestions: false,
              autocorrect: false,
              keyboardType: _doctor
                  ? TextInputType.visiblePassword
                  : TextInputType.number,
              textInputAction: TextInputAction.done,
              autofillHints: _doctor ? const [AutofillHints.password] : null,
              inputFormatters: _doctor
                  ? null
                  : [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
              onFieldSubmitted: (_) => _submitLogin(),
              onChanged: (_) => _clearError(),
              validator: (value) => (value?.length ?? 0) >= 4
                  ? null
                  : _doctor
                  ? _t(
                      'Parol kamida 4 belgidan iborat bo‘lsin.',
                      'Пароль должен содержать минимум 4 символа.',
                    )
                  : _t(
                      'PIN kod 4–10 xonali bo‘lsin.',
                      'ПИН-код должен содержать 4–10 цифр.',
                    ),
              style: const TextStyle(
                fontSize: 16,
                color: _ink,
                letterSpacing: 2,
              ),
              decoration:
                  _decoration(
                    _doctor
                        ? _t('Parolni kiriting', 'Введите пароль')
                        : _t('PIN kodni kiriting', 'Введите ПИН-код'),
                  ).copyWith(
                    prefixIcon: const Icon(
                      Icons.lock_outline_rounded,
                      size: 20,
                      color: Color(0xFF8493AA),
                    ),
                    suffixIcon: IconButton(
                      tooltip: _showSecret
                          ? _t('Yashirish', 'Скрыть')
                          : _t('Ko‘rsatish', 'Показать'),
                      onPressed: _isLoading
                          ? null
                          : () => setState(() => _showSecret = !_showSecret),
                      icon: Icon(
                        _showSecret
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                        color: _muted,
                      ),
                    ),
                  ),
            ),
            AnimatedSize(
              duration: _transition,
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: _transition,
                child: _error == null
                    ? const SizedBox.shrink(key: ValueKey('login-no-error'))
                    : Padding(
                        key: ValueKey(_error),
                        padding: const EdgeInsets.only(top: 16),
                        child: Semantics(
                          liveRegion: true,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1F2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.info_outline_rounded,
                                  color: Color(0xFFB42343),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    style: const TextStyle(
                                      color: Color(0xFFB42343),
                                      fontSize: 12,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 22),
            AnimatedScale(
              scale: _motionEnabled && _buttonPressed ? 0.97 : 1,
              duration: Duration(milliseconds: _motionEnabled ? 120 : 0),
              curve: Curves.easeOutCubic,
              child: AnimatedContainer(
                duration: Duration(milliseconds: _motionEnabled ? 350 : 0),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: _isLoading
                        ? (_doctor
                              ? const [Color(0xFF5EEAD4), Color(0xFF2DD4BF)]
                              : const [Color(0xFF789BF0), Color(0xFF6386DC)])
                        : (_doctor
                              ? const [Color(0xFF0D9488), Color(0xFF0F766E)]
                              : const [Color(0xFF2563EB), Color(0xFF1D4ED8)]),
                  ),
                  boxShadow: _isLoading
                      ? null
                      : [
                          BoxShadow(
                            color: _activeThemeColor.withValues(alpha: 0.42),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                          const BoxShadow(
                            color: Color(0x33FFFFFF),
                            blurRadius: 0,
                            offset: Offset(0, 1.5),
                            spreadRadius: 0,
                          ),
                        ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const ValueKey('login-submit'),
                    onTap: _isLoading ? null : _submitLogin,
                    onTapDown: _isLoading
                        ? null
                        : (_) => setState(() => _buttonPressed = true),
                    onTapUp: _isLoading
                        ? null
                        : (_) => setState(() => _buttonPressed = false),
                    onTapCancel: () => setState(() => _buttonPressed = false),
                    borderRadius: BorderRadius.circular(18),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 17,
                        horizontal: 20,
                      ),
                      child: AnimatedSwitcher(
                        duration: _transition,
                        child: Row(
                          key: ValueKey(_isLoading),
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_isLoading) ...[
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Flexible(
                              child: Text(
                                _isLoading
                                    ? _t('Kirilmoqda…', 'Входим…')
                                    : _t('Kirish', 'Войти'),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.3,
                                  shadows: [
                                    Shadow(
                                      color: Color(0x33000000),
                                      offset: Offset(0, 1.5),
                                      blurRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (!_isLoading) ...[
                              const SizedBox(width: 12),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 19,
                                color: Colors.white,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _roleSegmentCard({
    required String role,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    final selected = _role == role;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: '$title. $subtitle',
        excludeSemantics: true,
        onTap: _isLoading ? null : () => _selectRole(role),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('login-role-$role'),
            onTap: _isLoading ? null : () => _selectRole(role),
            borderRadius: BorderRadius.circular(18),
            child: AnimatedContainer(
              duration: _transition,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
              decoration: BoxDecoration(
                color: selected
                    ? (role == 'doctor'
                          ? const Color(0xFFF0FDFA)
                          : const Color(0xFFF0F5FF))
                    : const Color(0xFFFAFBFD),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected
                      ? (role == 'doctor'
                            ? const Color(0xFF2DD4BF)
                            : const Color(0xFF92B2FF))
                      : _line,
                  width: selected ? 1.8 : 1.2,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: 0.16),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                          spreadRadius: -1,
                        ),
                        const BoxShadow(
                          color: Colors.white,
                          blurRadius: 0,
                          offset: Offset(0, -1),
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: const Color(
                            0xFF64748B,
                          ).withValues(alpha: 0.04),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TweenAnimationBuilder<double>(
                        key: ValueKey('login-role-motion-$role'),
                        tween: Tween(end: selected ? 1 : 0),
                        duration: Duration(
                          milliseconds: _motionEnabled ? 520 : 0,
                        ),
                        curve: Curves.easeOutBack,
                        child: Wmax3DIcon.tile(icon, color: color, size: 36),
                        builder: (context, value, child) => Transform.translate(
                          offset: Offset(0, -3 * value),
                          child: Transform.rotate(
                            angle: -0.05 * value,
                            child: Transform.scale(
                              scale: 1 + 0.06 * value,
                              child: child,
                            ),
                          ),
                        ),
                      ),
                      AnimatedContainer(
                        duration: _transition,
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected ? color : Colors.transparent,
                          border: Border.all(
                            color: selected ? color : const Color(0xFFCBD5E1),
                            width: selected ? 0 : 1.5,
                          ),
                        ),
                        child: selected
                            ? const Icon(
                                Icons.check_rounded,
                                size: 13,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 34),
                    child: Text(
                      title,
                      maxLines: 2,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w700,
                        color: selected
                            ? (role == 'doctor'
                                  ? const Color(0xFF0F766E)
                                  : const Color(0xFF1D4ED8))
                            : _ink,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: _ink,
    ),
  );

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(
      color: Color(0xFF9AA8BC),
      fontSize: 14,
      letterSpacing: 0,
    ),
    filled: true,
    fillColor: const Color(0xFFF8FAFD),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: _line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: _activeThemeColor, width: 1.8),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFD54C66)),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFD54C66), width: 1.5),
    ),
    errorMaxLines: 3,
  );

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  void _showHelp() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _t('Hisobga kirish bo‘yicha yordam', 'Помощь со входом'),
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _t(
                    'Telefon raqamingizni tekshiring va to‘g‘ri hisob turini tanlang. Bemor va oila hisoblari PIN kod bilan, klinika xodimlari esa parol bilan kiradi.\n\nPIN yoki parolni unutgan bo‘lsangiz, hisobingizni bergan klinika xodimiga murojaat qiling.',
                    'Проверьте номер телефона и выберите тип аккаунта. Пациенты и члены семьи входят по ПИН-коду, сотрудники клиники — по паролю.\n\nЕсли вы забыли ПИН-код или пароль, обратитесь к сотруднику клиники, который выдал вам аккаунт.',
                  ),
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 14,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(
                    backgroundColor: _blue,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: Text(_t('Tushunarli', 'Понятно')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Accepts a local number or a pasted international Uzbek number.
/// Formats digits with clean readable spacing: XX XXX XX XX (e.g. 90 123 45 67)
class _UzPhoneFormatter extends TextInputFormatter {
  static const int _maxDigits = 9;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var newText = newValue.text;
    final oldText = oldValue.text;

    // Detect if user deleted a space with backspace
    if (newText.length < oldText.length) {
      final oldSelection = oldValue.selection;
      if (oldSelection.isCollapsed && oldSelection.end > 0) {
        final deletedIndex = oldSelection.end - 1;
        if (deletedIndex < oldText.length && oldText[deletedIndex] == ' ') {
          // A space was deleted. Also remove the preceding digit
          final beforeSpace = oldText
              .substring(0, deletedIndex)
              .replaceAll(RegExp(r'\D'), '');
          if (beforeSpace.isNotEmpty) {
            final trimmed = beforeSpace.substring(0, beforeSpace.length - 1);
            final after = oldText
                .substring(oldSelection.end)
                .replaceAll(RegExp(r'\D'), '');
            newText = trimmed + after;
          }
        }
      }
    }

    // Extract raw digits
    var digits = newText.replaceAll(RegExp(r'\D'), '');
    if (digits.length > _maxDigits && digits.startsWith('998')) {
      digits = digits.substring(3);
    }
    if (digits.length > _maxDigits) {
      digits = digits.substring(0, _maxDigits);
    }

    // Format digits: XX XXX XX XX
    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i == 2 || i == 5 || i == 7) {
        buffer.write(' ');
      }
      buffer.write(digits[i]);
    }
    final formatted = buffer.toString();

    // Map cursor position to formatted string based on digits count before cursor
    int digitsBeforeCursor = 0;
    final cursorEnd = newValue.selection.end.clamp(0, newText.length);
    for (int i = 0; i < cursorEnd; i++) {
      if (RegExp(r'\d').hasMatch(newText[i])) {
        digitsBeforeCursor++;
      }
    }
    if (digitsBeforeCursor > digits.length) {
      digitsBeforeCursor = digits.length;
    }

    int newCursorOffset = 0;
    int countedDigits = 0;
    while (newCursorOffset < formatted.length &&
        countedDigits < digitsBeforeCursor) {
      if (RegExp(r'\d').hasMatch(formatted[newCursorOffset])) {
        countedDigits++;
      }
      newCursorOffset++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursorOffset),
    );
  }
}
