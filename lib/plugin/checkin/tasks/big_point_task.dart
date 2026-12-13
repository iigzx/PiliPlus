import 'dart:async';

import 'package:PiliPlus/http/checkin.dart';
import 'package:PiliPlus/plugin/checkin/checkin_log.dart';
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
///  - 装扮商城必须走 complete/v2，旧 complete 会回 -500「服务器异常」；
///  - 频道页 / 会员购是异步落账，上报成功后等 8 秒再补读一次。
class BigPointTask extends CheckinTask {
  @override
  String get id => 'bigPoint';

  @override
  String get title => '大积分签到与任务';

  /// 能靠一次请求做完的浏览任务。
  /// kind: v2 = complete/v2，view = deliver（需先停 10 秒），mall = show 事件接口。
  static const List<({String code, String kind, String label, String? position})>
  _viewTasks = [
    (code: 'dress-view', kind: 'v2', label: '装扮商城', position: null),
    (code: 'animatetab', kind: 'view', label: '追番频道', position: 'jp_channel'),
    (code: 'filmtab', kind: 'view', label: '影视频道', position: 'tv_channel'),
    (code: 'vipmallview', kind: 'mall', label: '会员购', position: null),
  ];

  @override
  Future<CheckinResult> run(Account account) async {
    final mid = account.mid;
    final tag = 'BigPoint/$mid';
    final notes = <String>[];
    final errs = <String>[];

    // 浏览类 4 项（装扮商城/追番/影视/会员购）实测只给大会员发分：
    // 普通账号上报全部 code=0，但两轮复查始终 0/4、积分不动。
    // 提前判一次会员态，非会员直接跳过这 4 项，省 28 秒（10s + 8s + 8s）
    // 和 4 个注定无效的请求。签到本身仍然照做（签到给所有人）。
    final vip = await isVip(account);
    CheckinLog.i(tag, 'vip=$vip');

    // ---- 1. 签到 ----
    try {
      final info = await CheckinHttp.bpSignInfo(account);
      final signed =
          ((info['data'] as Map?)?['three_day_sign'] as Map?)?['signed'] ==
          true;
      if (signed) {
        notes.add('今日已签');
        CheckinLog.i(tag, 'sign: already signed');
      } else {
        final r = await CheckinHttp.bpSign(account);
        final code = r['code'];
        CheckinLog.i(tag, 'sign → code=$code msg=${r['message']}');
        if (code == 0 || code == 6007000) {
          // 6007000 = 今天已签过，属正常
          notes.add(code == 6007000 ? '今日已签' : '签到完成');
        } else {
          errs.add('签到 code=$code ${r['message'] ?? ''}');
        }
        // 复查：POST 返回 0 不等于真的签上
        final info2 = await CheckinHttp.bpSignInfo(account);
        final signed2 =
            ((info2['data'] as Map?)?['three_day_sign'] as Map?)?['signed'] ==
            true;
        CheckinLog.i(tag, 'sign recheck: signed=$signed2');
        if (!signed2) errs.add('签到复查未通过');
      }
    } on CheckinHttpError catch (e) {
      CheckinLog.e(tag, 'sign failed: ${e.message}');
      return fail('签到请求失败：${e.message}');
    }

    // ---- 2. 任务清单 ----
    Map<String, dynamic> combine;
    try {
      combine = await CheckinHttp.bpCombine(account);
    } on CheckinHttpError catch (e) {
      CheckinLog.e(tag, 'combine failed: ${e.message}');
      return fail('任务列表失败：${e.message}');
    }
    if (combine['code'] != 0) {
      CheckinLog.w(tag, 'combine code=${combine['code']}');
      return fail('任务列表返回 ${combine['code']}');
    }

    final before = _point(combine['data']);
    final flat = _flattenTasks(combine['data']);
    CheckinLog.i(tag, 'combine: point=$before tasks=${flat.length}');
    // 把服务端真实任务码全打出来：代码里靠 task_code 匹配，猜错的名字不会报错，
    // 只会「任务不出现」，靠这行才能发现漏了哪个。
    CheckinLog.i(
      tag,
      'tasks: ${flat.entries.map((e) => '${e.key}=${e.value['state']}').join(", ")}',
    );

    // ---- 3. state==0 的先领取（不领就算买了也不给分）----
    var claimed = 0;
    for (final entry in flat.entries) {
      if (entry.value['state'] != 0) continue;
      try {
        final j = await CheckinHttp.bpReceive(account, entry.key);
        final code = j['code'];
        if (code == 0) {
          claimed++;
        } else {
          CheckinLog.w(tag, 'receive ${entry.key} → code=$code ${j['message']}');
        }
      } on CheckinHttpError catch (e) {
        CheckinLog.w(tag, 'receive ${entry.key} failed: ${e.message}');
      }
    }
    if (claimed > 0) notes.add('代领 $claimed 项');

    // ---- 4. 一次性福利 bonus / privilege（旧 complete 接口）----
    for (final code in const ['bonus', 'privilege']) {
      final t = flat[code];
      if (t == null || t['state'] == 3) continue;
      try {
        final j = await CheckinHttp.bpComplete(account, code);
        CheckinLog.i(tag, 'complete($code) → ${j['code']} ${j['message'] ?? ''}');
        if (j['code'] != 0) {
          errs.add('${t['title'] ?? code}(code=${j['code']})');
        }
      } on CheckinHttpError catch (e) {
        CheckinLog.e(tag, 'complete($code) failed: ${e.message}');
        errs.add('${t['title'] ?? code}(网络)');
      }
    }

    // ---- 5. 浏览类任务 ----
    final pending = _viewTasks
        .where((t) => flat[t.code] != null && flat[t.code]!['state'] != 3)
        .toList();
    if (!vip && pending.isNotEmpty) {
      CheckinLog.i(
        tag,
        'skip ${pending.length} view tasks: 非大会员不发分',
      );
      pending.clear();
    }
    // 频道页要求「连续浏览 10 秒」，一次等够即可，不要每个任务各等 10 秒
    if (pending.any((t) => t.kind == 'view')) {
      CheckinLog.i(tag, '等待 10 秒再上报频道页任务');
      await Future<void>.delayed(const Duration(seconds: 10));
    }
    for (final t in pending) {
      try {
        late Map<String, dynamic> j;
        switch (t.kind) {
          case 'v2':
            j = await CheckinHttp.bpCompleteV2(account, t.code);
          case 'view':
            j = await CheckinHttp.bpView(account, t.position!);
          default:
            j = await CheckinHttp.bpMallEvent(account);
        }
        CheckinLog.i(
          tag,
          'report(${t.code}) → ${j['code']} ${j['message'] ?? ''}',
        );
        if (j['code'] != 0) {
          errs.add('${t.label}(code=${j['code']})');
        }
      } on CheckinHttpError catch (e) {
        CheckinLog.e(tag, 'report(${t.code}) failed: ${e.message}');
        errs.add('${t.label}(网络)');
      }
    }

    // ---- 6. 复查：state === 3 才算真完成 ----
    // 浏览类上报是异步落账的：实测会员账号 8 秒内就变 3，普通账号第一次复查
    // 仍 0/4。所以最多复查两轮（8s + 8s），别一次没落账就判死。
    var done = 0;
    var after = before;
    var notDone = <String>[];
    var recheckOk = true;
    for (var attempt = 1; attempt <= 2 && pending.isNotEmpty; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 8));
      try {
        final c2 = await CheckinHttp.bpCombine(account);
        after = _point(c2['data']);
        final flatAfter = _flattenTasks(c2['data']);
        done = 0;
        for (final t in pending) {
          if (flatAfter[t.code]?['state'] == 3) done++;
        }
        notDone = pending
            .where((t) => flatAfter[t.code]?['state'] != 3)
            .map((t) => '${t.label}(${flatAfter[t.code]?['state']})')
            .toList();
        CheckinLog.i(
          tag,
          'recheck#$attempt: point=$after (+${after - before}), '
              'done=$done/${pending.length}',
        );
        if (pending.isEmpty || notDone.isEmpty) break;
      } on CheckinHttpError catch (e) {
        CheckinLog.e(tag, 'recheck#$attempt failed: ${e.message}');
        recheckOk = false;
        // 复查本身失败 = 不知道有没有到账，按可重试处理
        errs.add('复查失败');
        break;
      }
    }
    if (pending.isNotEmpty && notDone.isNotEmpty) {
      // 上报返回 0 但状态没到 3：多数是任务确实有前置（如真看剧集），
      // 属业务结果，不算网络失败，只记日志。
      CheckinLog.w(tag, '未落账: ${notDone.join(",")}');
    }
    if (done > 0) notes.add('完成 $done 项浏览任务');
    if (after > before) notes.add('+${after - before} 积分');
    if (!recheckOk) {
      CheckinLog.w(tag, 'recheck unavailable -> will retry next start');
    }

    if (notes.isEmpty) notes.add('无新可领');

    if (errs.isNotEmpty) {
      CheckinLog.w(tag, 'finished with errors: ${errs.join(" | ")}');
      return fail('${notes.join('，')}；异常：${errs.join('、')}');
    }
    CheckinLog.i(tag, 'finished ok: ${notes.join("，")}');
    final signedNow = notes.first == '签到完成' || notes.contains('签到完成');
    return signedNow ? ok(notes.join('，')) : already(notes.join('，'));
  }

  static int _point(dynamic data) {
    if (data is! Map) return 0;
    final pi = data['point_info'];
    if (pi is! Map) return 0;
    final v = pi['point'];
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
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
