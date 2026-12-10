import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'session_controller.dart';

/// يربط دورة حياة التطبيق بـ [SessionController].
class LifecycleGuard extends StatefulWidget {
  const LifecycleGuard({super.key, required this.controller, required this.child});

  final SessionController controller;
  final Widget child;

  @override
  State<LifecycleGuard> createState() => _LifecycleGuardState();
}

class _LifecycleGuardState extends State<LifecycleGuard> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        widget.controller.onBackgrounded();
      case AppLifecycleState.resumed:
        widget.controller.onResumed();
      case AppLifecycleState.inactive:
      // inactive = سحب الإشعارات أو مركز التحكم، وهذا مو خروج.
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// يكلّم الكود الأصلي (Kotlin / Swift) عشان يعرف إذا الشاشة انقفلت.
class PlatformScreenStateProbe implements ScreenStateProbe {
  static const _channel = MethodChannel('library_focus/screen_state');

  @override
  Future<bool> isLockedNow() async =>
      await _channel.invokeMethod<bool>('isLockedNow') ?? false;

  @override
  Future<bool> wasLockedSinceReset() async =>
      await _channel.invokeMethod<bool>('wasLockedSinceReset') ?? false;

  @override
  Future<void> resetLockFlag() async {
    try {
      await _channel.invokeMethod<void>('resetLockFlag');
    } on MissingPluginException {
      // منصة بدون دعم (مثل الاختبارات)
    }
  }
}
