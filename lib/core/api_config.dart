/// Build-time settings.
///
/// Everything here comes from a compile-time define, so no secret or
/// machine-specific address is compiled into the source. The defines are read
/// from `dart_defines.json` (git-ignored), which Flutter accepts as a file:
///
/// ```bash
/// flutter run --dart-define-from-file=dart_defines.json
/// ```
///
/// The file is a plain JSON map, and `--dart-define` still works for a one-off
/// override — a value given on the command line wins over the file.
///
/// ```json
/// {
///   "API_BASE_URL": "http://192.168.1.20:8000",
///   "ZEGO_APP_ID": "123456789",
///   "ZEGO_APP_SIGN": ""
/// }
/// ```
///
/// `ZEGO_APP_SIGN` is only needed for AppSign auth; it stays empty with Token
/// auth, which is what the backend's token04 minting uses.
///
/// The defaults target the Android emulator, which reaches the developer
/// machine at `10.0.2.2`. A real phone cannot use that address: either point it
/// at the machine's LAN IP, or — more reliable, because it ignores the firewall
/// and the Wi-Fi network — plug it in over USB, run
/// `adb reverse tcp:8000 tcp:8000`, and set `http://127.0.0.1:8000`.
class ApiConfig {
  const ApiConfig({required this.baseUrl, required this.zego});

  final String baseUrl;
  final ZegoConfig zego;

  /// Defaults to the USB tunnel (`adb reverse tcp:8000 tcp:8000`), which works
  /// on a physical phone without firewall or Wi-Fi changes. An emulator needs
  /// `--dart-define=API_BASE_URL=http://10.0.2.2:8000` instead.
  static const String defaultBaseUrl =
      'https://platform-backend-92oz.onrender.com';

  factory ApiConfig.fromEnvironment() {
    const String override = String.fromEnvironment('API_BASE_URL');
    const String appIdText = String.fromEnvironment('ZEGO_APP_ID');
    const String appSign = String.fromEnvironment('ZEGO_APP_SIGN');

    return ApiConfig(
      baseUrl: override.isEmpty ? defaultBaseUrl : override,
      zego: ZegoConfig(appId: int.tryParse(appIdText) ?? 0, appSign: appSign),
    );
  }
}

/// The public half of the ZEGO project settings.
///
/// `appSign` is only used when the ZEGO console is still on AppSign
/// authentication. With Token authentication (what the backend's token04 minting
/// implies) the app logs in with a room token and the AppSign can be empty.
class ZegoConfig {
  const ZegoConfig({required this.appId, required this.appSign});

  final int appId;
  final String appSign;

  /// Without an AppID the SDK cannot be created at all, so the call screen
  /// falls back to signalling-only instead of crashing.
  bool get isConfigured => appId > 0;
}
