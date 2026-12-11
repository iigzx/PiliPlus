import 'package:PiliPlus/http/checkin.dart';
import 'package:PiliPlus/plugin/checkin/checkin_result.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

/// 签到任务基类 —— 所有签到模块都继承它，像积木一样挂进 [CheckinRegistry]。
///
/// 新增一个站点 / 一项福利时只需三步：
///  1. 继承 [CheckinTask]，实现 [run]（返回 [CheckinResult]）；
///  2. 在 [CheckinRegistry] 的 [builtinTasks] 里加一个实例；
///  3. 开关 key 自动为 `checkinTask_<id>`（设置页会出现对应开关）。
///
/// 契约：
///  - [run] 不得抛异常，任何失败都要转成 [CheckinStatus.failed] 的结果返回；
///  - 前置条件不满足（未登录 / 非大会员）返回 [CheckinStatus.skipped]，不算失败；
///  - 接口明确拒绝返回 [CheckinStatus.rejected]，不计入重试；
///  - 每个任务只处理传入的这一个 [account]，多账号由 [CheckinService] 逐个调度。
abstract class CheckinTask {
  /// 当前执行账号的 mid，由 [CheckinService] 在 run 前绑定。
  int _currentMid = 0;

  /// 由服务层在 run 前调用，绑定本次执行的账号。
  void bindAccount(int mid) => _currentMid = mid;

  /// 稳定唯一 id，用于开关 key、历史记录。
  String get id;

  /// 展示名。
  String get title;

  /// 没有显式开关记录时的默认值。子类可覆写为 false（例如客户端拿不到登录态的任务）。
  bool get defaultEnabled => true;

  /// 是否启用，读取设置页 `checkinTask_<id>` 开关。
  bool get enabled => Pref.taskEnabled(id, def: defaultEnabled);

  /// 执行签到，返回结果。
  Future<CheckinResult> run(Account account);

  /// 便捷：判断该账号是否大会员（需要额外请求 nav）。
  /// 网络失败时返回 false 并抛错由调用方处理，这里只做「明确非大会员」的判定。
  Future<bool> isVip(Account account) async {
    try {
      final j = await CheckinHttp.nav(account);
      if (j['code'] != 0) return false;
      final data = j['data'] as Map?;
      return data?['vipStatus'] == 1;
    } on CheckinHttpError {
      return false;
    }
  }

  CheckinResult ok(String message) => CheckinResult(
    taskId: id,
    title: title,
    accountMid: _currentMid,
    status: CheckinStatus.success,
    message: message,
  );

  CheckinResult already(String message) => CheckinResult(
    taskId: id,
    title: title,
    accountMid: _currentMid,
    status: CheckinStatus.already,
    message: message,
  );

  CheckinResult skip(String message) => CheckinResult(
    taskId: id,
    title: title,
    accountMid: _currentMid,
    status: CheckinStatus.skipped,
    message: message,
  );

  CheckinResult reject(String message) => CheckinResult(
    taskId: id,
    title: title,
    accountMid: _currentMid,
    status: CheckinStatus.rejected,
    message: message,
  );

  CheckinResult fail(String message) => CheckinResult(
    taskId: id,
    title: title,
    accountMid: _currentMid,
    status: CheckinStatus.failed,
    message: message,
  );
}
