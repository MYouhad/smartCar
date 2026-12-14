import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../shared/widgets/smartcar_logo.dart';
import '../../../home/presentation/pages/home_page.dart';
import '../../../onboarding/presentation/pages/onboarding_page.dart';
import '../../../profile/presentation/pages/edit_profile_page.dart';
import '../providers/splash_provider.dart';

class SplashPage extends ConsumerStatefulWidget {
  final bool useStaticFallback;

  const SplashPage({super.key, this.useStaticFallback = false});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final AnimationController _ambientController;
  late final Animation<double> _bgFade;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _lightSweep;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );

    _bgFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.38, curve: Curves.easeInOutCubic),
    );
    _logoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.15, 0.65, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.15, 0.72, curve: Curves.easeOutCubic),
      ),
    );
    _lightSweep = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.45, 0.95, curve: Curves.easeInOutSine),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.useStaticFallback || MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else {
        _controller.forward();
        _ambientController.repeat(reverse: true);
      }
      ref.read(splashProvider.notifier).initialize();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  void _navigateTo(SplashDestination destination) {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;

    final Widget target = switch (destination) {
      SplashDestination.home => const HomePage(),
      SplashDestination.profileCompletion => const EditProfilePage(),
      SplashDestination.onboarding => const OnboardingPage(),
    };

    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 650),
        pageBuilder: (_, __, ___) => target,
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOutCubic,
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<SplashState>(splashProvider, (previous, next) {
      if (next.status == SplashStatus.ready && next.destination != null) {
        _navigateTo(next.destination!);
      }
    });

    final splashState = ref.watch(splashProvider);

    if (widget.useStaticFallback) {
      return StaticSplashView(
        errorMessage: splashState.status == SplashStatus.error
            ? splashState.errorMessage
            : null,
        onRetry: () => ref.read(splashProvider.notifier).initialize(),
        onContinue: () => _navigateTo(SplashDestination.onboarding),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.surfaceDim,
      body: Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: _bgFade,
            child: AnimatedBuilder(
              animation: _ambientController,
              builder: (context, _) {
                return _ObsidianPlumBackground(
                  glowPulse: _ambientController.value,
                );
              },
            ),
          ),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _ambientController,
                      builder: (context, child) {
                        final floatY =
                            math.sin(_ambientController.value * math.pi) * -2.5;
                        return Transform.translate(
                          offset: Offset(0, floatY),
                          child: child,
                        );
                      },
                      child: FadeTransition(
                        opacity: _logoFade,
                        child: ScaleTransition(
                          scale: _logoScale,
                          child: const SmartCarLogo(
                            variant: SmartCarLogoVariant.horizontal,
                            symbolSize: 44,
                            wordmarkFontSize: 32,
                            onDarkBackground: true,
                          ),
                        ),
                      ),
                    ),
                    if (splashState.status == SplashStatus.error) ...[
                      const SizedBox(height: 28),
                      Text(
                        splashState.errorMessage ?? 'Initialization failed.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySm.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ElevatedButton(
                            onPressed: () =>
                                ref.read(splashProvider.notifier).initialize(),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(116, 42),
                            ),
                            child: const Text('Retry'),
                          ),
                          const SizedBox(width: 12),
                          TextButton(
                            onPressed: () =>
                                _navigateTo(SplashDestination.onboarding),
                            child: const Text(
                              'Continue',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // Subtle purple light sweep
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _lightSweep,
              builder: (context, _) {
                final t = _lightSweep.value;
                if (t <= 0.0 || t >= 1.0) return const SizedBox.shrink();
                final opacity = (t < 0.5 ? t * 2 : (1 - t) * 2) * 0.16;
                return FractionalTranslation(
                  translation: Offset(-1.2 + (t * 2.4), 0),
                  child: Transform.rotate(
                    angle: -0.35,
                    child: Container(
                      width: 120,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            Colors.transparent,
                            const Color(0xFFA855F7).withValues(alpha: opacity),
                            Colors.transparent,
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
}

/// Static fallback composition for reduced-motion or non-animated splash rendering.
class StaticSplashView extends StatelessWidget {
  final String? errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onContinue;

  const StaticSplashView({
    super.key,
    this.errorMessage,
    this.onRetry,
    this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceDim,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const _ObsidianPlumBackground(),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SmartCarLogo(
                      variant: SmartCarLogoVariant.horizontal,
                      symbolSize: 44,
                      wordmarkFontSize: 32,
                      onDarkBackground: true,
                    ),
                    if (errorMessage != null) ...[
                      const SizedBox(height: 28),
                      Text(
                        errorMessage!,
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySm.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (onRetry != null)
                            ElevatedButton(
                              onPressed: onRetry,
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(116, 42),
                              ),
                              child: const Text('Retry'),
                            ),
                          if (onContinue != null) ...[
                            const SizedBox(width: 12),
                            TextButton(
                              onPressed: onContinue,
                              child: const Text(
                                'Continue',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ObsidianPlumBackground extends StatelessWidget {
  final double glowPulse;

  const _ObsidianPlumBackground({this.glowPulse = 0.0});

  @override
  Widget build(BuildContext context) {
    final glowAlpha = (0x48 + (glowPulse * 0x1A)).round().clamp(0, 255);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Deep obsidian top fading smoothly into rich bottom plum
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0.0, 0.45, 0.78, 1.0],
              colors: [
                AppColors.surfaceDim,
                AppColors.surface,
                Color(0xFF280942),
                Color(0xFF420C5E),
              ],
            ),
          ),
        ),
        // Soft breathing bottom-up plum ambient glow
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.0, 1.05),
              radius: 0.92 + (glowPulse * 0.08),
              colors: [
                Color.fromARGB(glowAlpha, 116, 30, 168),
                const Color(0x0007030D),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
