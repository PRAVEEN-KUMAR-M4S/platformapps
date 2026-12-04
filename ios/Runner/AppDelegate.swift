import Flutter
import UIKit

/// iOS half of the lab.
///
/// Level 1 lessons (1-4). Each lesson registers one FlutterMethodChannel; the
/// channel objects are kept in `channels` so their lifetime is explicit.
@main
@objc class AppDelegate: FlutterAppDelegate {

  // Must match CHANNEL_01..04 in MainActivity.kt and the Dart services exactly.
  private let channel01 = "lab.platform_code_lab/lesson_01"
  private let channel02 = "lab.platform_code_lab/lesson_02"
  private let channel03 = "lab.platform_code_lab/lesson_03"
  private let channel04 = "lab.platform_code_lab/lesson_04"

  /// The engine retains the handler block; we retain the channels so it is
  /// obvious who owns them and we can nil a handler later if needed.
  private var channels: [FlutterMethodChannel] = []

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    guard let controller = window?.rootViewController as? FlutterViewController else {
      return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    let messenger = controller.binaryMessenger
    registerLesson01(messenger)
    registerLesson02(messenger)
    registerLesson03(messenger)
    registerLesson04(messenger)

    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Creates and retains a channel for a lesson.
  private func channel(named name: String, _ messenger: FlutterBinaryMessenger) -> FlutterMethodChannel {
    let channel = FlutterMethodChannel(name: name, binaryMessenger: messenger)
    channels.append(channel)
    return channel
  }

  // -------------------------------------------------------------------
  // Lesson 1 — no arguments, String out.
  // -------------------------------------------------------------------
  private func registerLesson01(_ messenger: FlutterBinaryMessenger) {
    channel(named: channel01, messenger).setMethodCallHandler { call, result in
      // Handlers run on the main queue. Never block it: network, disk or crypto
      // work belongs on another queue, with `result` called back on the main one.
      switch call.method {
      case "getPlatformVersion":
        result("iOS " + UIDevice.current.systemVersion)
      default:
        // Becomes MissingPluginException on the Dart side, same as Android's
        // result.notImplemented().
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // -------------------------------------------------------------------
  // Lesson 2 — Map in, Map out, and the argument types as Swift sees them.
  // -------------------------------------------------------------------
  private func registerLesson02(_ messenger: FlutterBinaryMessenger) {
    channel(named: channel02, messenger).setMethodCallHandler { call, result in
      guard call.method == "compute" else {
        result(FlutterMethodNotImplemented)
        return
      }

      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "BAD_ARGS",
                            message: "Expected a Map, got \(String(describing: call.arguments))",
                            details: nil))
        return
      }

      // Swift type mapping: Dart int AND Dart double both arrive as NSNumber.
      // `args["a"] as? Int` works for 5 but returns nil for 5.0, so read NSNumber
      // and convert explicitly. Dart null would arrive as NSNull, not nil.
      guard let a = (args["a"] as? NSNumber)?.doubleValue,
            let b = (args["b"] as? NSNumber)?.doubleValue else {
        result(FlutterError(code: "BAD_ARGS",
                            message: "'a' and 'b' must both be numbers",
                            details: ["a": typeName(args["a"]), "b": typeName(args["b"])]))
        return
      }

      // NSNull() is how a Swift dictionary carries a null value across the codec;
      // a plain Swift nil cannot be stored in a [String: Any].
      let quotient: Any = b == 0 ? NSNull() : a / b

      result([
        "sum": a + b,
        "difference": a - b,
        "product": a * b,
        "quotient": quotient,
        "nativeTypes": ["a": typeName(args["a"]), "b": typeName(args["b"])],
      ])
    }
  }

  /// The runtime type as Swift sees it — the point of lesson 2.
  private func typeName(_ value: Any?) -> String {
    guard let value = value else { return "nil" }
    if value is NSNull { return "NSNull (Dart null)" }
    return String(describing: type(of: value))
  }

  // -------------------------------------------------------------------
  // Lesson 3 — real platform APIs.
  // -------------------------------------------------------------------
  private func registerLesson03(_ messenger: FlutterBinaryMessenger) {
    channel(named: channel03, messenger).setMethodCallHandler { call, result in
      guard call.method == "getDeviceInfo" else {
        result(FlutterMethodNotImplemented)
        return
      }

      // batteryLevel is -1 until monitoring is enabled, and always -1 on the
      // simulator. Enabling it costs a little power, so do it only when needed.
      UIDevice.current.isBatteryMonitoringEnabled = true
      let level = UIDevice.current.batteryLevel

      let info: [String: Any] = [
        "batteryLevel": level < 0 ? -1 : Int((level * 100).rounded()),
        "deviceModel": "\(UIDevice.current.model) (\(self.machineIdentifier()))",
        "osVersion": "iOS \(UIDevice.current.systemVersion)",
        // Android has an API level, iOS does not: send null rather than invent one.
        "apiLevel": NSNull(),
        "appVersion": self.appVersion(),
      ]
      result(info)
    }
  }

  /// "iPhone15,2" style identifier, which UIDevice does not expose directly.
  private func machineIdentifier() -> String {
    var size = 0
    sysctlbyname("hw.machine", nil, &size, nil, 0)
    var machine = [CChar](repeating: 0, count: size)
    sysctlbyname("hw.machine", &machine, &size, nil, 0)
    return String(cString: machine)
  }

  private func appVersion() -> String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    return "\(version) (build \(build))"
  }

  // -------------------------------------------------------------------
  // Lesson 4 — success, error, notImplemented, delayed reply.
  // -------------------------------------------------------------------
  private func registerLesson04(_ messenger: FlutterBinaryMessenger) {
    channel(named: channel04, messenger).setMethodCallHandler { call, result in
      switch call.method {
      case "alwaysSucceeds":
        result("native says hi")

      case "divide":
        guard let args = call.arguments as? [String: Any],
              let a = (args["a"] as? NSNumber)?.doubleValue,
              let b = (args["b"] as? NSNumber)?.doubleValue else {
          result(FlutterError(code: "BAD_ARGS", message: "Expected {a, b} as numbers", details: nil))
          return
        }
        if b == 0 {
          // FlutterError(code:message:details:) is the iOS equivalent of
          // result.error(...): Dart receives PlatformException with these fields.
          result(FlutterError(code: "DIVIDE_BY_ZERO",
                              message: "Cannot divide \(a) by zero",
                              details: ["a": a, "b": b]))
        } else {
          result(a / b)
        }

      case "legacyExperimental":
        result(FlutterMethodNotImplemented)

      case "slowSuccess":
        // Answer on the main queue after the work would have finished. Calling
        // `result` from a background queue also works, but keeping replies on the
        // main queue avoids ordering surprises with other channel traffic.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
          result("...arrived 1.5 s later, from the main queue")
        }

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
