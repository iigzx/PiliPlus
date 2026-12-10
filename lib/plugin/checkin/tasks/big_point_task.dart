import 'dart:async';

import 'package:PiliPlus/http/checkin.dart';
import 'package:PiliPlus/plugin/checkin/checkin_result.dart';
import 'package:PiliPlus/plugin/checkin/checkin_task.dart';
import 'package:PiliPlus/utils/accounts/account.dart';

/// App 端「赚大积分」：签到 + 浏览类任务 + 一次性福利。
///
/// 关键判定（来自 userscripts 实测）：
///  - three_day_sign.signed 是今天签没签的唯一可靠依据；
///  - 任务 state 0=未领取 1=已领取 3=已完成，只有 3 才算真完成；
///  - complete 返回 code 0 不代表发分（观看剧集没有真实观看记录时也 success），
///    因此一律复查 combine，以 state === 3 为准；
///  - 频道页 / 会员购是异步落账，上报成功后等 8 秒再补读一次。
class BigPointTask extends CheckinTask {
  @override
  String get id => 'bigPoint';

  @override
  String get title => '大积分签到与任务';

  // 能靠一次请求做完的浏览任务：key=task_code，value=上报方式
  static const Map<String, String> _viewTasks = {
    'dress-view': 'complete',
    'animatetab': 'jp_channel',
    'filmtab': 'tv_channel',
  };

  @override
  Future<CheckinResult> run(Account account) async {
    final notes = <String>[];
    var failed = false;

    // ---- 1. 签到 ----
    try {
      final info = await CheckinHttp.bpSignInfo(account);
      final data = info['data'] as Map?;
      final signed = data == null
          ? false
          : ((data['three_day_sign'] as Map?)?['signed'] == true);
      if (!signed) {
        final r = await CheckinHttp.bpSign(account);
        // 6007000 = 今天已签，正常
        if (r['code'] == 0 || r['code'] == 6007000) {
          notes.add('签到成功');
        } else {
          notes.add('签到失败（${r['code']}）');
          failed = true;
        }
        // 复查，确认真的签上了
        final info2 = await CheckinHttp.bpSignInfo(account);
        final signed2 =
            ((info2['data'] as Map?)?['three_day_sign'] as Map?)?['signed'] ==
            true;
        notes.add(signed2 ? '已确认' : '复查未确认');
        if (!signed2) failed = true;
      } else {
        notes.add('今日已签');
      }
    } on CheckinHttpError catch (e) {
      return fail('签到请求失败：${e.message}');
    }

    // ---- 2. 任务清单 ----
    Map<String, dynamic> combine;
    try {
      combine = await CheckinHttp.bpCombine(account);
    } on CheckinHttpError catch (e) {
      return fail('任务列表失败：${e.message}');
    }
    if (combine['code'] != 0) {
      return fail('任务列表返回 ${combine['code']}');
    }

    final flat = _flattenTasks(combine['data']);
    final pendingReceive = <String>[];
    for (final entry in flat.entries) {
      if (entry.value['state'] == 0) pendingReceive.add(entry.key);
    }

    // 先代领所有 state=0 的任务
    for (final code in pendingReceive) {
      try {
        final j = await CheckinHttp.bpReceive(account, code);
        if (j['code'] != 0) failed = true;
      } on CheckinHttpError {
        failed = true;
      }
    }
    if (pendingReceive.isNotEmpty) {
      notes.add('代领 ${pendingReceive.length} 项');
    }

    // 一次性福利：bonus / privilege，走旧 complete 接口
    for (final code in const ['bonus', 'privilege']) {
      final t = flat[code];
      if (t != null && t['state'] != null && t['state'] != 3) {
        try {
          final j = await CheckinHttp.bpComplete(account, code);
          if (j['code'] != 0) failed = true;
        } on CheckinHttpError {
          failed = true;
        }
      }
    }

    // 浏览类任务：先上报，再复查
    final needRecheck = <String>[];
    for (final entry in _viewTasks.entries) {
      final code = entry.key;
      final t = flat[code];
      if (t == null || t['state'] == 3) continue;
      final how = entry.value;
      try {
        if (how == 'complete') {
          await CheckinHttp.bpReceive(account, code);
          await CheckinHttp.bpComplete(account, code);
        } else {
          // 频道页：模拟停留 10 秒后上报（userscripts 也是固定等待）
          await Future<void>.delayed(const Duration(seconds: 10));
          await CheckinHttp.bpView(account, how);
        }
        needRecheck.add(code);
      } on CheckinHttpError {
        failed = true;
      }
    }

    // 会员购：异步落账，上报后统一等 8 秒补读
    if (needRecheck.isNotEmpty) {
      await Future<void>.delayed(const Duration(seconds: 8));
    }
    try {
      final after = await CheckinHttp.bpCombine(account);
      final flatAfter = _flattenTasks(after['data']);
      var done = 0;
      for (final code in needRecheck) {
        if (flatAfter[code]?['state'] == 3) done++;
      }
      if (done > 0) notes.add('完成 $done 项浏览任务');
    } on CheckinHttpError catch (e) {
      notes.add('复查失败：${e.message}');
      failed = true;
    }

    if (failed) {
      return fail(notes.join('，'));
    }
    if (notes.any((n) => n.contains('签到成功'))) {
      return ok(notes.join('，'));
    }
    return already(notes.join('，'));
  }

  /// 把 task_info.modules[].common_task_item[] 拍平成 task_code -> item。
  static Map<String, Map> _flattenTasks(dynamic data) {
    final result = <String, Map>{};
    if (data is! Map) return result;
    final modules = (data['task_info'] as Map?)?['modules'];
    if (modules is! List) return result;
    for (final m in modules) {
      if (m is! Map) continue;
      final items = m['common_task_item'];
      if (items is! List) continue;
      for (final item in items) {
        if (item is! Map) continue;
        final code = item['task_code'];
        if (code is String) result[code] = item;
      }
    }
    return result;
  }
}
