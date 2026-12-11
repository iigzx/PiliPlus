/// 签到任务的执行结果。
///
/// 每个任务跑完都必须返回一个 [CheckinResult]，由 [CheckinService] 统一汇总、
/// 落盘历史并决定是否通知。状态语义与 userscripts 里的签到脚本保持一致：
/// 先判「已完成」，再判「成功」，业务拒绝不挂账，网络/未知失败才计入重试。
enum CheckinStatus {
  /// 本次真的领到了东西（余额 / 积分有变化）。
  success,

  /// 今天已经领过 / 已签到，无需重复动作。
  already,

  /// 前置条件不满足，主动跳过（未登录、非大会员、任务未完成等）。
  skipped,

  /// 接口明确拒绝了（业务错误码），只记录不重试。
  rejected,

  /// 网络错误 / 超时 / 未知异常，可恢复，计入重试。
  failed;

  bool get isOk => this == success || this == already;

  String get label => switch (this) {
    success => '成功',
    already => '已完成',
    skipped => '跳过',
    rejected => '拒绝',
    failed => '失败',
  };
}

/// 一条签到结果。可序列化到 Hive（见 [toJson] / [fromJson]）。
class CheckinResult {
  final String taskId;
  final String title;
  final CheckinStatus status;
  final String message;
  final DateTime at;

  /// 执行该任务的账号 mid（用于多账号历史展示）。
  final int accountMid;

  CheckinResult({
    required this.taskId,
    required this.title,
    required this.status,
    required this.message,
    this.accountMid = 0,
    DateTime? at,
  }) : at = at ?? DateTime.now();

  bool get isOk => status.isOk;

  Map<String, dynamic> toJson() => {
    'taskId': taskId,
    'title': title,
    'status': status.name,
    'message': message,
    'accountMid': accountMid,
    'at': at.millisecondsSinceEpoch,
  };

  /// 反序列化。
  ///
  /// 签名刻意用 `Map`（不是 `Map<String, dynamic>`）：Hive 里读出来的是
  /// `_Map<dynamic, dynamic>`，直接用 `as Map<String, dynamic>` 会在启动时抛
  /// 类型转换异常——历史记录一旦非空，App 就再也起不来。
  factory CheckinResult.fromJson(Map json) => CheckinResult(
    taskId: json['taskId']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    status: CheckinStatus.values.firstWhere(
      (e) => e.name == json['status'],
      orElse: () => CheckinStatus.failed,
    ),
    message: json['message']?.toString() ?? '',
    accountMid: _asInt(json['accountMid']),
    at: DateTime.fromMillisecondsSinceEpoch(_asInt(json['at'])),
  );

  static int _asInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  @override
  String toString() =>
      '[${accountMid > 0 ? '$accountMid ' : ''}$title] ${status.label}: $message';
}
