import 'package:PiliPlus/http/checkin.dart';
import 'package:PiliPlus/plugin/checkin/checkin_log.dart';
import 'package:PiliPlus/plugin/checkin/checkin_result.dart';
import 'package:PiliPlus/plugin/checkin/checkin_task.dart';
import 'package:PiliPlus/utils/accounts/account.dart';

/// 大会员每日 10 经验。
///
/// 失败码 235006 表示「今天还没看视频，前置任务没完成」——不是脚本故障，
/// 按跳过处理；235004 是刚领完的几十秒内重复调用，按已完成处理。
class VipExperienceTask extends CheckinTask {
  @override
  String get id => 'vipExperience';

  @override
  String get title => '大会员每日经验';

  @override
  Future<CheckinResult> run(Account account) async {
    final tag = 'VipExp/${account.mid}';
    if (!await isVip(account)) {
      CheckinLog.i(tag, 'skip: not vip');
      return skip('非大会员');
    }
    try {
      final j = await CheckinHttp.vipExpAdd(account);
      final code = j['code'];
      CheckinLog.i(tag, 'vipExpAdd -> code=$code msg=${j['message']}');
      if (code == 0) return ok('+10 经验');
      // 69198「用户经验已经领取」/ 235004 刚领完的重复调用 —— 都是已领，不是失败
      if (code == 69198) return already('今日经验已领');
      if (code == 235004) return already('刚刚已领过');
      if (code == 235006) return skip('今天还没看视频，看完再领');
      return fail('领取失败（$code ${j['message'] ?? ''}）'.trim());
    } on CheckinHttpError catch (e) {
      CheckinLog.e(tag, 'vipExpAdd failed: ${e.message}');
      return fail('网络错误：${e.message}');
    }
  }
}
