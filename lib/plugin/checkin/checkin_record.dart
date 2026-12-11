import 'package:PiliPlus/plugin/checkin/checkin_result.dart';

/// 一次完整签到运行的历史记录。
class CheckinRecord {
  final DateTime at;
  final List<CheckinResult> results;

  const CheckinRecord({required this.at, required this.results});

  /// 所有任务都成功 / 已完成 / 跳过才算这次运行干净。
  bool get allOk => results.isNotEmpty && results.every((e) => e.isOk);

  bool get hasFailed => results.any((e) => e.status == CheckinStatus.failed);

  Map<String, dynamic> toJson() => {
    'at': at.millisecondsSinceEpoch,
    'results': results.map((e) => e.toJson()).toList(),
  };

  /// 反序列化。签名用 `Map` 而非 `Map<String, dynamic>`：Hive 读出来的是
  /// `_Map<dynamic, dynamic>`，强转会抛异常并让启动崩溃（见 [CheckinResult.fromJson]）。
  factory CheckinRecord.fromJson(Map json) {
    final raw = json['results'];
    final results = <CheckinResult>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is Map) {
          try {
            results.add(CheckinResult.fromJson(e));
          } catch (_) {
            // 单条坏数据不该拖垮整段历史
          }
        }
      }
    }
    return CheckinRecord(
      at: DateTime.fromMillisecondsSinceEpoch(_asInt(json['at'])),
      results: results,
    );
  }

  static int _asInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }
}
