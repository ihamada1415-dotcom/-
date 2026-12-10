import Flutter
import UIKit

/// يفرّق بين قفل الشاشة (ما يحرق الجلسة) والخروج لتطبيق ثاني (يحرق الجلسة).
///
/// iOS ما يعطي حدث رسمي لقفل الشاشة، فنستخدم إشعارات "Protected Data":
/// تنرسل لما الجهاز ينقفل وعليه رمز مرور. لو الجهاز بدون رمز مرور،
/// قفل الشاشة بينحسب خروج من التطبيق.
final class ScreenStateChannel {
  static let shared = ScreenStateChannel()

  private var lockedSinceReset = false
  private var channel: FlutterMethodChannel?

  private init() {
    let center = NotificationCenter.default
    center.addObserver(
      forName: UIApplication.protectedDataWillBecomeUnavailableNotification,
      object: nil, queue: .main
    ) { [weak self] _ in self?.lockedSinceReset = true }
  }

  func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "library_focus/screen_state", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "isLockedNow":
        result(!UIApplication.shared.isProtectedDataAvailable)
      case "wasLockedSinceReset":
        result(self.lockedSinceReset)
      case "resetLockFlag":
        self.lockedSinceReset = !UIApplication.shared.isProtectedDataAvailable
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }
}
