import 'package:PiliPlus/http/checkin.dart';
import 'package:PiliPlus/plugin/checkin/checkin_log.dart';
import 'package:PiliPlus/plugin/checkin/checkin_result.dart';
import 'package:PiliPlus/plugin/checkin/checkin_task.dart';
import 'package:PiliPlus/utils/accounts/account.dart';

/// 大会员月度权益（B 币券 / 会员购券 / 漫画券等），每 31 天一轮。
///
/// 权益清单每项 {type, state}，state === 1 表示已领。
/// 这些 type 实测领不到（接口返回「活动已过期」/「账号异常」/「参数错误」），
/// 直接过滤，避免每天打无意义的请求：
const Set<int> _deadTypes = {18, 20, 26, 27, 200};

/// 超大专属：只有 super_vip 才可能领到。这里没有 super_vip 标记时跳过。
const Set<int> _superOnly = {21, 24, 25};

class VipPrivilegeTask extends CheckinTask {
  @override
  String get id => 'vipPrivilege';

  @override
  String get title => '大会员月度权益';

  @override
  Future<CheckinResult> run(Account account) async {
    final tag = 'VipPrivilege/${account.mid}';
    if (!await isVip(account)) {
      CheckinLog.i(tag, 'skip: not vip');
      return skip('非大会员');
    }
    Map<String, dynamic> list;
    try {
      list = await CheckinHttp.vipPrivilege(account);
    } on CheckinHttpError catch (e) {
      CheckinLog.e(tag, 'vipPrivilege failed: ${e.message}');
      return fail('读取权益清单失败：${e.message}');
    }
    if (list['code'] != 0) {
      return fail('权益清单返回 ${list['code']}');
    }

    // data 有两种形态：`{list: [...]}`（web 接口实际返回）或直接 `[...]`。
    // 只按 List 转会在真账号上抛类型异常，必须两种都认。
    final data = list['data'];
    final List items;
    if (data is List) {
      items = data;
    } else if (data is Map && data['list'] is List) {
      items = data['list'] as List;
    } else {
      CheckinLog.w(tag, 'unexpected data shape: ${data.runtimeType}');
      items = const [];
    }
    final claimed = <String>[];
    final failed = <String>[];
    var alreadyGot = 0;
    var skipped = 0;

    for (final raw in items) {
      if (raw is! Map) continue;
      final type = raw['type'];
      if (type is! int) continue;
      if (_deadTypes.contains(type) || _superOnly.contains(type)) {
        skipped++;
        continue;
      }
      if (raw['state'] == 1) {
        skipped++;
        continue;
      }

      try {
        final j = await CheckinHttp.vipReceive(account, type);
        CheckinLog.i(tag, 'receive type=$type -> ${j['code']} ${j['message'] ?? ''}');
        if (j['code'] == 0) {
          claimed.add('$type');
        } else if (j['code'] == 69818 ||
            j['code'] == 69819 ||
            j['code'] == 235004) {
          // 69818「你已领取过该权益」/ 69819 同类 / 235004 重复调用：都算已领
          alreadyGot++;
        } else {
          failed.add('$type(${j['code']})');
        }
      } on CheckinHttpError catch (e) {
        failed.add('$type(${e.message})');
      }
    }

    CheckinLog.i(
      tag,
      'claimed=${claimed.join(",")} already=$alreadyGot '
          'failed=${failed.join(",")} skipped=$skipped',
    );
    if (claimed.isNotEmpty) {
      return ok('领取 ${claimed.length} 项：${claimed.join('、')}');
    }
    if (failed.isNotEmpty) {
      return fail('部分失败：${failed.join('、')}');
    }
    return already('今日无新权益可领（已领/下线 ${skipped + alreadyGot} 项）');
  }
}
