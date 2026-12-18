import 'dart:io' show Platform;

import 'package:PiliPlus/utils/device_fp.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';

/// 运行环境的真实设备值，对齐官方 App 请求里的设备字段：
///
/// - `model`   = `Build.MODEL`（fp 的 MD5 入参 + UA / device_name）
/// - `radio`   = `Build.getRadioVersion()`（fp 的 MD5 入参，逗号原样）
/// - `osVer`   = `Build.VERSION.RELEASE`（Android 16 → `16`）
/// - `network` = `ConnectivityMonitor.getNetwork()` 映射：
///   wifi→2，mobile→1，其它（ethernet/vpn/none）→0
///
/// 账号设置里对应字段留空时用这里的值，填了则以账号为准。
abstract final class DeviceEnv {
  /// 读不到时的兜底（真机 RMX6688 抓包值）
  static const String fallbackOsVer = '16';
  static const String fallbackNetwork = '0';
  static const String fallbackModel = DeviceFp.defaultModel;
  static const String fallbackRadio = DeviceFp.defaultRadio;

  static const MethodChannel _channel = MethodChannel(
    'com.example.piliplus/device',
  );

  static String _osVer = fallbackOsVer;
  static String _network = fallbackNetwork;
  static String _model = fallbackModel;
  static String _radio = fallbackRadio;

  static String get osVer => _osVer;
  static String get network => _network;
  static String get model => _model;
  static String get radio => _radio;

  static Future<void>? _initFuture;

  /// 启动时调用一次；后续再调复用同一个 Future。
  static Future<void> init() => _initFuture ??= _init();

  static Future<void> _init() async {
    try {
      if (Platform.isAndroid) {
        final info = await DeviceInfoPlugin().androidInfo;
        final release = info.version.release.trim();
        if (release.isNotEmpty) _osVer = release;
        final model = info.model.trim();
        if (model.isNotEmpty) _model = model;
        // Build.getRadioVersion() 只能从原生拿
        try {
          final radio = await _channel.invokeMethod<String>('radioVersion');
          if (radio != null && radio.trim().isNotEmpty) {
            _radio = radio.trim();
          }
        } catch (_) {}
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
    // 真机值到位 → 丢掉可能用兜底值算过的 fp 缓存
    DeviceFp.invalidate();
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
