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

  factory CheckinRecord.fromJson(Map<String, dynamic> json) => CheckinRecord(
    at: DateTime.fromMillisecondsSinceEpoch(json['at'] as int? ?? 0),
    results: (json['results'] as List<dynamic>? ?? [])
        .map((e) => CheckinResult.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}
