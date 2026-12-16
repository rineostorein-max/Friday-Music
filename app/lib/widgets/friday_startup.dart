import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_brand.dart';

/// Displays the real brand on a black first Flutter frame while Android
/// services open. Never adds a fixed delay to app initialization.
class FridayStartupGate extends StatefulWidget {
  const FridayStartupGate({
    required this.initialize,
    required this.app,
    super.key,
  });

  final Future<void> Function() initialize;
  final Widget app;

  @override
  State<FridayStartupGate> createState() => _FridayStartupGateState();
}

class _FridayStartupGateState extends State<FridayStartupGate> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await widget.initialize();
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) =>
      _ready ? widget.app : const FridayStartupScreen();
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
                      image: AssetImage('assets/icons/musify_icon.png'),
                      width: 122,
                      height: 122,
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
