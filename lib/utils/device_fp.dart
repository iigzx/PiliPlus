import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// 设备指纹（`fp_local` / `fp_remote`）的生成，对齐官方 App 的行为。
///
/// 官方算法（反编译 + 真机逐字节复现，见 Bilibili-RE
/// `docs/02-架构与组件/03-设备指纹与BUVID.md` §8）：
///
/// ```
/// fp = MD5(buvid + model + radio)     // 32 位小写 hex，buvid 必须用 remote
///    + yyyyMMddHHmmss                 // 14 位，24 小时制
///    + 16 位随机 hex                   // 8 字节
///    + 2 位校验                        // 前 62 位按字节求和 % 256
/// ```
///
/// 三个必坑（踩过）：
/// 1. `buvid` 用 remote 值不是 local；
/// 2. `model` 用 `Build.MODEL` 原样（大写）；
/// 3. `radio` 不能省，`Build.getRadioVersion()` 里的逗号原样保留。
///
/// 同一 (buvid, model, radio) 生成时前 32 位固定，后半段（时间戳 + 随机）每次不同；
/// 官方是生成一次后写 RawKV 持久复用，这里进程内缓存一份，行为等价。
abstract final class DeviceFp {
  /// 真机实测默认值（realme RMX6688），可在设置里改
  static const String defaultModel = 'RMX6688';
  static const String defaultRadio = 'M_V3_P10,M_V3_P10';

  static final Random _random = Random();

  /// 进程内固定的 session_id：4 字节随机 → 8 位 hex。
  /// 官方在 `com.bilibili.lib.foundation.C42165a` 的 static 块里也是这么生成的。
  static final String sessionId = randomHex(8);

  static String randomHex(int length) {
    const chars = '0123456789abcdef';
    final buf = StringBuffer();
    for (var i = 0; i < length; i++) {
      buf.write(chars[_random.nextInt(16)]);
    }
    return buf.toString();
  }

  static String _fmt(DateTime t) {
    String p4(int v) => v.toString().padLeft(4, '0');
    String p2(int v) => v.toString().padLeft(2, '0');
    return '${p4(t.year)}${p2(t.month)}${p2(t.day)}'
        '${p2(t.hour)}${p2(t.minute)}${p2(t.second)}';
  }

  /// 生成一条 fp（不做缓存，每次时间戳/随机段都不同）
  static String generate({
    required String buvid,
    required String model,
    required String radio,
    DateTime? now,
  }) {
    final head = md5.convert(utf8.encode('$buvid$model$radio')).toString();
    final raw = head + _fmt(now ?? DateTime.now()) + randomHex(16);
    final sum = utf8.encode(raw).fold<int>(0, (a, b) => a + b) % 256;
    return raw + sum.toRadixString(16).padLeft(2, '0');
  }

  /// 同 (buvid, model, radio) 复用同一条 fp（进程内缓存）。
  /// 官方是写 RawKV 持久复用；这里进程内复用即可。
  static final Map<String, String> _cache = {};

  static String cached({
    required String buvid,
    required String model,
    required String radio,
  }) {
    final key = '$buvid|$model|$radio';
    final hit = _cache[key];
    if (hit != null) return hit;
    final fp = generate(buvid: buvid, model: model, radio: radio);
    _cache[key] = fp;
    return fp;
  }

  /// 清缓存（用户改了 buvid/model/radio 后调用，让下次重新生成）
  static void invalidate() => _cache.clear();
}
