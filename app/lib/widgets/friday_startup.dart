import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_brand.dart';

/// Keeps the original logo visible during mandatory initialization and an
/// optional, short wait for the actual Home widget to prepare its first shelf.
class FridayStartupGate extends StatefulWidget {
  const FridayStartupGate({
    required this.initialize,
    required this.app,
    this.waitForHome = false,
    this.warmupLimit = const Duration(seconds: 3),
    super.key,
  });

  final Future<void> Function() initialize;
  final Widget app;
  final bool waitForHome;
  final Duration warmupLimit;

  @override
  State<FridayStartupGate> createState() => _FridayStartupGateState();
}

typedef FridayHomePreparation = Future<void> Function(
  bool Function() stillWaiting,
);

/// Lets the real Home screen report readiness without opening a second catalog.
class FridayStartupWarmupScope extends InheritedWidget {
  const FridayStartupWarmupScope({
    required this.prepare,
    this.waitingForHome = false,
    required super.child,
    super.key,
  });

  final void Function(FridayHomePreparation) prepare;
  final bool waitingForHome;

  static FridayStartupWarmupScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FridayStartupWarmupScope>();

  @override
  bool updateShouldNotify(FridayStartupWarmupScope oldWidget) =>
      waitingForHome != oldWidget.waitingForHome;
}

class _FridayStartupGateState extends State<FridayStartupGate> {
  bool _initialized = false;
  bool _waitingForHome = false;
  bool _homeClaimed = false;
  Timer? _warmupTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await widget.initialize();
      if (!mounted) return;
      setState(() {
        _initialized = true;
        _waitingForHome = widget.waitForHome;
      });
      if (_waitingForHome) {
        _warmupTimer = Timer(widget.warmupLimit, _reveal);
      }
    });
  }

  void _prepare(FridayHomePreparation preparation) {
    if (!_waitingForHome || _homeClaimed) return;
    _homeClaimed = true;
    unawaited(
      Future<void>.microtask(() async {
        try {
          if (mounted && _waitingForHome) {
            await preparation(() => mounted && _waitingForHome);
          }
        } catch (_) {
          // The optional warmup must not prevent normal startup.
        } finally {
          _reveal();
        }
      }),
    );
  }

  void _reveal() {
    if (!mounted || !_waitingForHome) return;
    _warmupTimer?.cancel();
    _warmupTimer = null;
    setState(() => _waitingForHome = false);
  }

  @override
  void dispose() {
    _warmupTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.topLeft,
    fit: StackFit.expand,
    children: [
      if (_initialized)
        FridayStartupWarmupScope(
          prepare: _prepare,
          waitingForHome: _waitingForHome,
          child: ExcludeSemantics(
            excluding: _waitingForHome,
            child: IgnorePointer(ignoring: _waitingForHome, child: widget.app),
          ),
        ),
      if (!_initialized || _waitingForHome)
        const FridayStartupScreen(key: ValueKey('friday-launch-splash')),
    ],
  );
}

class FridayStartupScreen extends StatelessWidget {
  const FridayStartupScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.black,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ColoredBox(
            color: Colors.black,
            child: SizedBox.expand(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: Image(
                      key: ValueKey('friday-startup-logo'),
                      // Same 288dp canvas and same foreground as Android 12+.
                      image: AssetImage(
                        'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_adaptive_fore.png',
                      ),
                      width: 288,
                      height: 288,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 72),
                      child: Text(
                        appDisplayName,
                        style: TextStyle(
                          fontFamily: 'paytoneOne',
                          color: Colors.white,
                          fontSize: 23,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
