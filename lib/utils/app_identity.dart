import 'package:PiliPlus/utils/storage_pref.dart';

/// App 端客户端身份（全局参数）。
///
/// `build` / `channel` 是「客户端是什么版本、什么渠道」的全局设置，
/// 不是按账号分的 —— 所以放这里，统一供请求参数、UA、statistics 共用。
///
/// 留空则回落上游默认值（8.43.0 / 8430300 / master）。
abstract final class AppIdentity {
  static const int defaultBuild = 8430300;
  static const String defaultVersion = '8.43.0';
  static const String defaultChannel = 'master';

  static int get build {
    final v = int.tryParse(Pref.appBuild.trim());
    return (v != null && v > 0) ? v : defaultBuild;
  }

  static String get version {
    final b = build;
    if (b == defaultBuild) return defaultVersion;
    return versionFromBuild(b);
  }

  /// 由 versionCode 推版本名。
  ///
  /// B 站主 App 的 build 规则：`major*1e6 + minor*1e4 + 300 + patch*100`
  /// （9.23.0→9230300、8.43.0→8430300、9.22.0→9220300）。
  static String versionFromBuild(int b) {
    final major = b ~/ 1000000;
    final minor = (b % 1000000) ~/ 10000;
    final tail = b % 10000;
    final patch = tail >= 300 ? (tail - 300) ~/ 100 : tail ~/ 100;
    return '$major.$minor.$patch';
  }

  static String get channel {
    final c = Pref.appChannel.trim();
    return c.isEmpty ? defaultChannel : c;
  }

  static String get userAgent =>
      'Mozilla/5.0 BiliDroid/$version (bbcallen@gmail.com) os/android '
      'model/android mobi_app/android build/$build channel/$channel '
      'innerVer/$build osVer/15 network/2';

  static String get statistics =>
      '{"appId":1,"platform":3,"version":"$version","abtest":""}';
}
