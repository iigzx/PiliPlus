import 'package:PiliPlus/plugin/checkin/checkin_record.dart';
import 'package:PiliPlus/plugin/checkin/checkin_registry.dart';
import 'package:PiliPlus/plugin/checkin/checkin_result.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// 签到调度服务（GetX 单例）。
///
/// 多账号：遍历 [Accounts.account] 里所有已登录账号，每个账号跑一遍所有启用的任务。
/// 任务是否可执行（如大会员专属）由任务内部按账号判定，服务层不假设主账号。
///
/// 去重：只有「所有账号的所有任务都 ok」才写 lastCheckinDate；否则下次启动重试。
class CheckinService extends GetxService {
  static CheckinService get instance => Get.find<CheckinService>();

  static const int _maxHistory = 30;

  final RxBool running = false.obs;

  /// 当前正在处理的账号 mid（UI 展示进度用）。
  final RxInt currentMid = 0.obs;

  final RxList<CheckinRecord> history = <CheckinRecord>[].obs;

  @override
  void onInit() {
    super.onInit();
    _loadHistory();
  }

  void _loadHistory() {
    history.value = Pref.checkinHistory
        .map((e) => CheckinRecord.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void _saveHistory() {
    final trimmed = history
        .take(_maxHistory)
        .map((e) => e.toJson())
        .toList(growable: false);
    Pref.checkinHistory = trimmed;
  }

  String _today() {
    final d = DateTime.now();
    final p = (n) => n.toString().padLeft(2, '0');
    return '${d.year}-${p(d.month)}-${p(d.day)}';
  }

  /// 应用启动时调用：开启开关 + 有登录账号 + 今天没跑过，才自动签到。
  Future<void> maybeRunOnStartup() async {
    if (!Pref.enableCheckin) return;
    if (Accounts.account.values.isEmpty) return;
    if (Pref.lastCheckinDate == _today()) return;
    await runNow(notify: !Pref.checkinSilent);
  }

  /// 立即执行所有账号的签到。
  Future<List<CheckinResult>> runNow({bool notify = true}) async {
    if (running.value) return const [];
    running.value = true;
    final results = <CheckinResult>[];

    try {
      final accounts = Accounts.account.values.where((a) => a.isLogin).toList();
      final tasks = CheckinRegistry.enabled;

      for (final account in accounts) {
        currentMid.value = account.mid;
        for (final task in tasks) {
          task.bindAccount(account.mid);
          try {
            results.add(await task.run(account));
          } catch (e) {
            results.add(task.fail('未预期错误：$e'));
          }
        }
      }
      currentMid.value = 0;

      final record = CheckinRecord(at: DateTime.now(), results: results);
      history.insert(0, record);
      _saveHistory();

      if (record.allOk) {
        Pref.lastCheckinDate = _today();
      }
      if (notify) _notify(record);
      debugPrint(
        '[CheckinService] ${accounts.length} accounts, ${results.length} results, allOk=${record.allOk}',
      );
      return results;
    } finally {
      running.value = false;
      currentMid.value = 0;
    }
  }

  void _notify(CheckinRecord record) {
    final lines = record.results.map((e) => e.toString()).toList();
    Get.snackbar(
      record.allOk ? '自动签到完成' : '自动签到有失败项',
      lines.join('\n'),
      snackPosition: SnackPosition.BOTTOM,
      duration: const Duration(seconds: 6),
    );
  }
}
