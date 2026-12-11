import 'package:PiliPlus/http/checkin.dart';
import 'package:PiliPlus/plugin/checkin/checkin_log.dart';
import 'package:PiliPlus/plugin/checkin/checkin_result.dart';
import 'package:PiliPlus/plugin/checkin/checkin_task.dart';
import 'package:PiliPlus/utils/accounts/account.dart';

/// B 站游戏中心 Biu 币：每日签到 + 领取已完成任务的奖励。
///
/// 判定顺序（来自 userscripts 实测）：
///  - can_sign_in === 1 才签；0 表示今日已签；
///  - 任务 status === 0 是未完成，硬领会返回 -11203，跳过；
///  - 签到返回 -101 表示登录态失效。
class BiuCoinTask extends CheckinTask {
  @override
  String get id => 'biuCoin';

  @override
  String get title => '游戏中心 Biu 币';

  /// 默认关闭：h5 接口只认 `.biligame.com` 域的 SESSDATA，客户端登录拿不到这份 cookie，
  /// 实测恒返回 -101。留着开关是为了以后 SSO 打通时能一键启用。
  @override
  bool get defaultEnabled => false;

  static int _rewardSum(dynamic rewards) {
    if (rewards is! List) return 0;
    var sum = 0;
    for (final r in rewards) {
      if (r is Map) sum += (r['num'] as int?) ?? 0;
    }
    return sum;
  }

  @override
  Future<CheckinResult> run(Account account) async {
    final tag = 'BiuCoin/${account.mid}';
    Map<String, dynamic> info;
    try {
      info = await CheckinHttp.biuSignInfo(account);
    } on CheckinHttpError catch (e) {
      CheckinLog.e(tag, 'biuSignInfo failed: ${e.message}');
      return fail('读取签到信息失败：${e.message}');
    }
    CheckinLog.i(tag, 'biuSignInfo -> code=${info['code']}');
    if (info['code'] == -101) {
      // 先试一次 SSO 预热：访问 app.biligame.com 让 jar 收下 .biligame.com 的 cookie
      final warmed = await CheckinHttp.biuWarmup(account);
      CheckinLog.i(tag, 'warmup: biligame SESSDATA=$warmed');
      if (warmed) {
        try {
          info = await CheckinHttp.biuSignInfo(account);
          CheckinLog.i(tag, 'biuSignInfo retry -> code=${info['code']}');
        } on CheckinHttpError catch (e) {
          CheckinLog.w(tag, 'biuSignInfo retry failed: ${e.message}');
        }
      }
    }
    if (info['code'] == -101) {
      CheckinLog.w(tag, 'biu -101: 客户端没有 .biligame.com 登录态');
      return skip('Biu 币需 biligame 域登录态，客户端拿不到（默认关闭）');
    }
    if (info['code'] != 0) {
      CheckinLog.w(tag, 'biuSignInfo code=${info['code']} ${info['message'] ?? ''}');
      return fail('签到信息返回 ${info['code']}');
    }

    final data = info['data'] as Map?;
    final notes = <String>[];
    var gained = 0;
    var failed = false;

    // ---- 签到 ----
    if (data?['can_sign_in'] == 1) {
      try {
        final j = await CheckinHttp.biuSign(account);
        CheckinLog.i(tag, 'biuSign -> ${j['code']} ${j['message'] ?? ''}');
        if (j['code'] == 0) {
          final reward = (j['data'] as Map?)?['reward'] as Map?;
          final num = _rewardSum(reward?['rewards']);
          final day = reward?['day'] ?? '?';
          gained += num;
          notes.add('签到 +$num（第 $day 天）');
        } else if (j['code'] == -101) {
          return skip('签到返回未登录');
        } else {
          notes.add('签到失败（${j['code']}）');
          failed = true;
        }
      } on CheckinHttpError catch (e) {
        notes.add('签到失败（${e.message}）');
        failed = true;
      }
    } else {
      final rules = (data?['reward_rule_list'] as List?) ?? const [];
      final days = rules.where((e) => e is Map && e['rewarded'] == true).length;
      notes.add('今日已签（累计 $days 天）');
    }

    // ---- 任务奖励 ----
    try {
      final tl = await CheckinHttp.biuTaskList(account);
      final groups = ((tl['data'] as Map?)?['task_group_list'] as List?) ?? const [];
      var claimed = 0;
      for (final g in groups) {
        if (g is! Map) continue;
        final tasks = g['task_list'] as List? ?? const [];
        for (final t in tasks) {
          if (t is! Map) continue;
          if (t['status'] == 0) continue; // 未完成，领了会被拒
          final id = t['task_id'];
          if (id == null) continue;
          try {
            final j = await CheckinHttp.biuTaskReward(account, '$id');
            CheckinLog.i(tag, 'biuTaskReward($id) -> ${j['code']} ${j['message'] ?? ''}');
            if (j['code'] == 0) {
              gained += _rewardSum(t['reward_rule_list']);
              claimed++;
            } else if (j['code'] == -11203) {
              // 已领取，正常
            } else {
              failed = true;
            }
          } on CheckinHttpError {
            failed = true;
          }
        }
      }
      if (claimed > 0) notes.add('领奖 $claimed 项');
    } on CheckinHttpError catch (e) {
      notes.add('任务列表失败：${e.message}');
      failed = true;
    }

    // ---- 余额 ----
    try {
      final b = await CheckinHttp.biuBalance(account);
      final balance = (b['data'] as Map?)?['balance'];
      if (balance != null) notes.add('余额 $balance');
    } on CheckinHttpError {
      // 余额非关键，忽略
    }

    CheckinLog.i(tag, 'done: ${notes.join("，")} failed=$failed');
    if (gained > 0) notes.add('本次 +$gained');
    if (failed) return fail(notes.join('，'));
    if (notes.any((n) => n.contains('签到 +'))) return ok(notes.join('，'));
    return already(notes.join('，'));
  }
}
