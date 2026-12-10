import 'package:PiliPlus/plugin/checkin/checkin_task.dart';
import 'package:PiliPlus/plugin/checkin/tasks/big_point_task.dart';
import 'package:PiliPlus/plugin/checkin/tasks/biu_coin_task.dart';
import 'package:PiliPlus/plugin/checkin/tasks/vip_experience_task.dart';
import 'package:PiliPlus/plugin/checkin/tasks/vip_privilege_task.dart';

/// 签到任务注册表 —— 积木的插槽。
///
/// 新增模块只需在 [_builtin] 里加一行，服务层会自动发现、排序、执行，
/// 无需改动 [CheckinService] 或 UI。
abstract final class CheckinRegistry {
  static final List<CheckinTask> _builtin = <CheckinTask>[
    VipExperienceTask(),
    VipPrivilegeTask(),
    BigPointTask(),
    BiuCoinTask(),
  ];

  /// 全部已注册任务（只读视图）。
  static List<CheckinTask> get all => List.unmodifiable(_builtin);

  /// 当前启用的任务。
  static List<CheckinTask> get enabled =>
      _builtin.where((e) => e.enabled).toList();

  static CheckinTask? byId(String id) {
    for (final task in _builtin) {
      if (task.id == id) return task;
    }
    return null;
  }
}
