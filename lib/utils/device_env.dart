import 'dart:io' show Platform;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';

/// 运行环境的真实值，对齐官方 UA 里的 `osVer` / `network`。
///
/// 官方（`p000/f203.java`）：
/// - `osVer/` = `Build.VERSION.RELEASE`（Android 16 → `16`）
/// - `network/` = `ConnectivityMonitor.getNetwork()` 映射：
///   wifi(1) → 2，mobile(2) → 1，其它（ethernet/vpn/none/other）→ 0
///
/// 账号设置里的 `osVer` / `network` 留空时用这里的值，填了则以账号为准。
abstract final class DeviceEnv {
  /// 读不到时的兜底（真机 RMX6688 抓包值）
  static const String fallbackOsVer = '16';
  static const String fallbackNetwork = '0';

  static String _osVer = fallbackOsVer;
  static String _network = fallbackNetwork;

  static String get osVer => _osVer;
  static String get network => _network;

  static Future<void>? _initFuture;

  /// 启动时调用一次；后续再调复用同一个 Future。
  static Future<void> init() => _initFuture ??= _init();

  static Future<void> _init() async {
    try {
      if (Platform.isAndroid) {
        final info = await DeviceInfoPlugin().androidInfo;
        final release = info.version.release.trim();
        if (release.isNotEmpty) _osVer = release;
      } else if (Platform.isIOS) {
        final info = await DeviceInfoPlugin().iosInfo;
        final major = info.systemVersion.split('.').first.trim();
        if (major.isNotEmpty) _osVer = major;
      }
    } catch (_) {}

    await _refreshNetwork();
    try {
      Connectivity().onConnectivityChanged.listen((list) {
        _network = _map(list);
      });
    } catch (_) {}
  }

  static Future<void> _refreshNetwork() async {
    try {
      _network = _map(await Connectivity().checkConnectivity());
    } catch (_) {}
  }

  static String _map(List<ConnectivityResult> list) {
    if (list.contains(ConnectivityResult.wifi)) return '2';
    if (list.contains(ConnectivityResult.mobile)) return '1';
    return '0';
  }
}
