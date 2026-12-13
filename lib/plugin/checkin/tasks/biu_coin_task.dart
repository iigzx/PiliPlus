import 'package:PiliPlus/http/checkin.dart';
import 'package:PiliPlus/plugin/checkin/checkin_log.dart';
import 'package:PiliPlus/plugin/checkin/checkin_result.dart';
import 'package:PiliPlus/plugin/checkin/checkin_task.dart';
import 'package:PiliPlus/utils/accounts/account.dart';

/// B 站游戏中心 Biu 币：每日签到 + 领取已完成任务的奖励。
///
/// 鉴权链路（逆向 `tv.danmaku.bili` 9.23.0 确认，见
/// `Bilibili-RE/DELIVERY-BiuCoin-v1-static.md`）：
///  - 没有换票接口。官方在登录成功那一刻由 `WebkitCookieHelper` 把同一批
///    cookie **值**复制写进 passport 下发的每个 domain（含 `.biligame.com`）。
///  - 服务端从不下发 `.biligame.com` 的 cookie，所以「先 GET 落地页」永远拿不到。
///  - 因此本任务开跑前必须先把 cookie 镜像过去（[CheckinHttp.biuMirrorCookies]）。
///  - `csrf_token` 就是 `bili_jct` 原文，无派生。
///
/// 业务判定：
///  - `can_sign_in == 1` 才签，0 表示今日已签；
///  - 任务 `status == 0` 是未完成，硬领会返回 `-11203`，跳过；
///  - `-101` 表示登录态不可用（cookie 过期或镜像失败）。
class BiuCoinTask extends CheckinTask {
  @override
  String get id => 'biuCoin';

  @override
  String get title => '游戏中心 Biu 币';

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

    // ---- 0. 把 .bilibili.com 的 cookie 镜像到 .biligame.com ----
    final mirrored = await CheckinHttp.biuMirrorCookies(account);
    CheckinLog.i(tag, 'mirror cookies -> $mirrored');
    if (!mirrored) {
      CheckinLog.w(tag, 'mirror failed: jar 里没有 SESSDATA');
      return skip('本机未保存 SESSDATA，无法构造 biligame 登录态');
    }

    // ---- 1. 登录态探针：比业务接口的 -101 更早定位问题 ----
    try {
      final me = await CheckinHttp.biuMyInfo(account);
      final data = me['data'] as Map?;
      final mid = data?['mid'];
      // vip 是同服务器给的会员态，比主站 nav 可靠；用来预判 -707，省一次白打
      final vip = data?['vip'] as Map?;
      final vipStatus = vip?['vip_status'];
      CheckinLog.i(
        tag,
        'myinfo -> code=${me['code']} mid=$mid vip_status=$vipStatus',
      );
      if (me['code'] != 0) {
        return skip('biligame 不认这个登录态（code=${me['code']}）');
      }
    } on CheckinHttpError catch (e) {
      CheckinLog.e(tag, 'myinfo failed: ${e.message}');
      return fail('登录态探针失败：${e.message}');
    }

    // ---- 2. 签到状态 ----
    Map<String, dynamic> info;
    try {
      info = await CheckinHttp.biuSignInfo(account);
    } on CheckinHttpError catch (e) {
      CheckinLog.e(tag, 'biuSignInfo failed: ${e.message}');
      return fail('读取签到信息失败：${e.message}');
    }
    CheckinLog.i(tag, 'biuSignInfo -> code=${info['code']}');
    if (info['code'] == -101) {
      return skip('biligame 登录态失效，请重新登录 B 站账号');
    }
    if (info['code'] == -707) {
      // 「功能还未开放，敬请期待~」：该账号没开 Biu 币功能（普通账号常见），
      // 不是故障，不该拖累 allOk。
      CheckinLog.i(tag, 'biu not available for this account (-707)');
      return skip('该账号未开通 Biu 币功能');
    }
    if (info['code'] != 0) {
      CheckinLog.w(
        tag,
        'biuSignInfo code=${info['code']} ${info['message'] ?? ''}',
      );
      return fail('签到信息返回 ${info['code']}');
    }

    final data = info['data'] as Map?;
    final notes = <String>[];
    var gained = 0;
    var failed = false;

    // ---- 3. 签到 ----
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
      // rewarded 实测可能是 true / 1 / "1" 三种，不能只判 == true
      // （之前一直显示「累计 0 天」就是这个原因）
      final days = rules.where((e) {
        if (e is! Map) return false;
        final v = e['rewarded'];
        return v == true || v == 1 || v == '1';
      }).length;
      CheckinLog.i(
        tag,
        'signInfo: can_sign_in=${data?['can_sign_in']} '
            'rules=${rules.length} rewarded=$days',
      );
      notes.add('今日已签（累计 $days 天）');
    }

    // ---- 4. 任务奖励 ----
    try {
      final tl = await CheckinHttp.biuTaskList(account);
      final tlData = tl['data'];
      final groups =
          ((tlData as Map?)?['task_group_list'] as List?) ?? const [];
      final itemCount = groups.fold<int>(
        0,
        (n, g) => n +
            ((g is Map && g['task_list'] is List)
                ? (g['task_list'] as List).length
                : 0),
      );
      CheckinLog.i(
        tag,
        'taskList -> code=${tl['code']} data=${tlData == null ? 'null' : tlData.runtimeType} '
            'groups=${groups.length} items=$itemCount',
      );
      var claimed = 0;
      var rewardDenied = 0;
      var pendingTodo = 0;
      for (final g in groups) {
        if (g is! Map) continue;
        final tasks = g['task_list'] as List? ?? const [];
        for (final t in tasks) {
          if (t is! Map) continue;
          final id = t['task_id'];
          final status = t['status'];
          // TaskItem 常量：0=UNCOMPLETED 1=PENDING(待领取) 2=COMPLETED(已领取)
          CheckinLog.i(
            tag,
            'task id=$id status=$status name=${t['name'] ?? '-'}',
          );
          if (id == null) continue;
          // 只有 status==1 才是「待领取」；0 要先去完成任务，2 已经领过
          if (status != 1) {
            if (status == 0) pendingTodo++;
            continue;
          }
          try {
            final j = await CheckinHttp.biuTaskReward(account, '$id');
            CheckinLog.i(
              tag,
              'biuTaskReward($id) -> ${j['code']} ${j['message'] ?? ''}',
            );
            if (j['code'] == 0) {
              gained += _rewardSum(t['reward_rule_list']);
              claimed++;
            } else if (j['code'] == -1017) {
              // 风控统一出口：需要极验/图片验证码，客户端做不了，跳过该项
              rewardDenied++;
              CheckinLog.w(tag, 'task $id needs captcha (-1017)');
            } else if (j['code'] == -707) {
              // 功能未开放，当日熔断
              return skip('该账号未开通 Biu 币功能（-707）');
            } else if (j['code'] == -908) {
              // CODE_FORBID：该任务禁止操作，跳过
            } else {
              CheckinLog.w(tag, 'task $id failed code=${j['code']}');
              failed = true;
            }
          } on CheckinHttpError catch (e) {
            CheckinLog.w(tag, 'task $id network: ${e.message}');
            failed = true;
          }
        }
      }
      if (claimed > 0) notes.add('领奖 $claimed 项');
      if (rewardDenied > 0) notes.add('需验证码 $rewardDenied 项');
      if (pendingTodo > 0) notes.add('待完成 $pendingTodo 项');
    } on CheckinHttpError catch (e) {
      notes.add('任务列表失败：${e.message}');
      failed = true;
    }

    // ---- 5. 余额 ----
    try {
      final b = await CheckinHttp.biuBalance(account);
      final balance = (b['data'] as Map?)?['balance'];
      CheckinLog.i(tag, 'balance -> code=${b['code']} value=$balance');
      if (balance != null) notes.add('余额 $balance');
    } on CheckinHttpError catch (e) {
      CheckinLog.w(tag, 'balance failed: ${e.message}');
    }

    if (gained > 0) notes.add('本次 +$gained');
    CheckinLog.i(tag, 'done: ${notes.join("，")} failed=$failed');
    if (failed) return fail(notes.join('，'));
    if (notes.any((n) => n.contains('签到 +'))) return ok(notes.join('，'));
    return already(notes.join('，'));
  }
}
