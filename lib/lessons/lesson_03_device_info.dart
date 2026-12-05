import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/lesson03_device_info_service.dart';
import '../widgets/lesson_scaffold.dart';
import '../widgets/output_card.dart';

/// Lesson 3 screen: read battery, model, OS and app version natively.
class Lesson03DeviceInfo extends StatefulWidget {
  const Lesson03DeviceInfo({super.key});

  @override
  State<Lesson03DeviceInfo> createState() => _Lesson03DeviceInfoState();
}

class _Lesson03DeviceInfoState extends State<Lesson03DeviceInfo> {
  final DeviceInfoService _service = DeviceInfoService();

  bool _busy = false;
  bool _failed = false;
  List<String> _lines = const <String>['No data yet — press Load.'];

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _failed = false;
      _lines = const <String>['Reading platform APIs…'];
    });

    try {
      final DeviceInfo info = await _service.getDeviceInfo();
      if (!mounted) return;
      setState(() {
        _lines = <String>[
          'batteryLevel : ${info.batteryLevel == null || info.batteryLevel! < 0 ? 'unknown (-1)' : '${info.batteryLevel}%'}',
          'deviceModel  : ${info.deviceModel}',
          'osVersion    : ${info.osVersion}',
          'apiLevel     : ${info.apiLevel ?? 'null (iOS sends NSNull)'}',
          'appVersion   : ${info.appVersion}',
          'isPhysicalDevice  : ${info.isPhysicalDevice}',
          'locale            : ${info.locale}',
          'screenWidthDp     : ${info.screenWidthDp}',
        ];
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _lines = const <String>[
          'MissingPluginException — is the channel registered in MainActivity/AppDelegate?',
        ];
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _lines = <String>[
          'PlatformException(code: ${error.code})',
          error.message ?? '',
        ];
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LessonScaffold(
      title: '3 · Native device info',
      summary:
          'One call, four real platform reads. Watch which keys are missing on which platform: '
          'that asymmetry is normal and belongs in your Dart model, not in the UI.',
      channelName: DeviceInfoService.channelName,
      content: <Widget>[
        FilledButton.icon(
          onPressed: _busy ? null : _load,
          icon: const Icon(Icons.developer_board),
          label: Text(_busy ? 'Loading…' : 'Load device info'),
        ),
        const SizedBox(height: 12),
        OutputCard(title: 'Native snapshot', lines: _lines, isError: _failed),
      ],
      howItWorks: const <String>[
        'Dart: invokeMethod("getDeviceInfo") with no arguments.',
        'Android: BatteryManager.getIntProperty(BATTERY_PROPERTY_CAPACITY), Build.MODEL, Build.VERSION.RELEASE, PackageManager.getPackageInfo(...).versionName.',
        'iOS: UIDevice.current (batteryLevel needs isBatteryMonitoringEnabled = true first), sysctl hw.machine, systemVersion, Bundle.main Info.plist.',
        'Both return a map of primitives; StandardMessageCodec decodes it into Map<String, dynamic> where apiLevel is null on iOS.',
      ],
      commonMistakes: const <String>[
        'Reading iOS batteryLevel without enabling battery monitoring: you always get -1.',
        'Treating -1 as "0%": -1 means "unknown", so model it as nullable in Dart.',
        'Calling getPackageInfo with the old int flags on API 33+ and ignoring the deprecation — the SDK 33 overload uses PackageInfoFlags.of(0).',
        'Returning richer objects like Build or UIDevice directly: they are not codec types. Flatten to primitives.',
        'Assuming the emulator/simulator reports a battery: it usually does not.',
      ],
      tryItYourself: const <String>[
        'Add "isPhysicalDevice" (Android: Build.FINGERPRINT does not contain "generic"; iOS: TARGET_OS_SIMULATOR) and a "locale" key.',
        'Return "screenWidthDp" from native resources and compare it with MediaQuery.of(context).size — a classic case where Dart already knew the answer.',
      ],
    );
  }
}
