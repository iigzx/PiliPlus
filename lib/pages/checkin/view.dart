import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_insets_safe_area.dart';
import 'package:PiliPlus/pages/setting/widgets/switch_item.dart';
import 'package:PiliPlus/plugin/checkin/checkin_log.dart';
import 'package:PiliPlus/plugin/checkin/checkin_record.dart';
import 'package:PiliPlus/plugin/checkin/checkin_registry.dart';
import 'package:PiliPlus/plugin/checkin/checkin_service.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 自动签到设置 / 状态页。
class CheckinPage extends StatefulWidget {
  const CheckinPage({super.key, this.showAppBar = true});

  final bool showAppBar;

  @override
  State<CheckinPage> createState() => _CheckinPageState();
}

class _CheckinPageState extends State<CheckinPage> {
  final CheckinService _service = Get.find<CheckinService>();

  @override
  Widget build(BuildContext context) {
    final showAppBar = widget.showAppBar;
    final padding = MediaQuery.viewPaddingOf(context);
    final tasks = CheckinRegistry.all;

    return SimpleScaffold(
      appBar: showAppBar ? AppBar(title: const Text('自动签到')) : null,
      body: ViewInsetsSafeArea(
        child: ListView(
          padding: padding.copyWith(
            top: 20,
            left: 20 + (showAppBar ? padding.left : 0),
            right: 20 + (showAppBar ? padding.right : 0),
            bottom: padding.bottom + 100,
          ),
          children: [
            const Text(
              '每天首次启动 App 时自动执行一次，结果记在下方。复用已验证的 B 站签到接口。',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),

            SetSwitchItem(
              title: '启用自动签到',
              subtitle: '每天首次启动自动执行',
              setKey: SettingBoxKey.enableCheckin,
              defaultVal: false,
            ),
            SetSwitchItem(
              title: '静默模式',
              subtitle: '只记历史，不弹通知',
              setKey: SettingBoxKey.checkinSilent,
              defaultVal: true,
            ),

            const SizedBox(height: 16),
            const Text('签到模块', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            ...tasks.map(
              (task) => SetSwitchItem(
                title: task.title,
                subtitle: task.defaultEnabled ? null : '默认关闭：需要额外登录态',
                setKey: 'checkinTask_${task.id}',
                defaultVal: task.defaultEnabled,
              ),
            ),

            const SizedBox(height: 20),
            Obx(() {
              final running = _service.running.value;
              final mid = _service.currentMid.value;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FilledButton.icon(
                    onPressed: running ? null : () => _service.runNow(notify: true),
                    icon: running
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                    label: Text(running ? '签到中…' : '立即签到（全部账号）'),
                  ),
                  if (running && mid > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('正在处理账号 $mid …', style: const TextStyle(fontSize: 12)),
                    ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _showLogDialog,
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: const Text('查看签到日志'),
                  ),
                ],
              );
            }),

            const SizedBox(height: 24),
            const Text('签到历史', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Obx(() {
              final records = _service.history;
              if (records.isEmpty) {
                return const Text('暂无记录', style: TextStyle(fontSize: 13));
              }
              return Column(
                children: records.map(_buildRecord).toList(),
              );
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _showLogDialog() async {
    final path = await CheckinLog.path;
    final text = await CheckinLog.tail(maxLines: 300);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('签到日志', style: TextStyle(fontSize: 16)),
        content: SizedBox(
          width: 720,
          height: 460,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                path,
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    text,
                    style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await CheckinLog.clear();
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('清空'),
          ),
          // 手机上没有 root 也能把日志拿出来：直接走系统分享。
          // 桌面端 ShareUtils.shareText 会退化成复制到剪贴板。
          TextButton(
            onPressed: () => ShareUtils.shareText(text),
            child: const Text('分享'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Widget _buildRecord(CheckinRecord record) {    final time = record.at;
    final p = (n) => n.toString().padLeft(2, '0');
    final stamp = '${time.month}/${time.day} ${p(time.hour)}:${p(time.minute)}';
    final ok = !record.hasFailed;
    return Card(
      child: ExpansionTile(
        leading: Icon(
          ok ? Icons.check_circle : Icons.error_outline,
          color: ok ? Colors.green : Colors.orange,
        ),
        title: Text('$stamp ${ok ? '完成' : '有失败项'}'),
        children: record.results.map<Widget>((r) {
          return ListTile(
            title: Text('${r.title} · ${r.status.label}', style: const TextStyle(fontSize: 13)),
            subtitle: Text(r.message, style: const TextStyle(fontSize: 12)),
          );
        }).toList(),
      ),
    );
  }
}
