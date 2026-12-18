import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/stateful_builder.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/pages/params_help_page.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/api_type.dart';
import 'package:PiliPlus/utils/device_env.dart';
import 'package:PiliPlus/utils/device_fp.dart';
import 'package:PiliPlus/utils/login_utils.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

List<SettingsModel> get privacySettings => [
  NormalModel(
    onTap: (context, setState) => Get.toNamed('/blackListPage'),
    title: '黑名单管理',
    subtitle: '已拉黑用户',
    leading: const Icon(Icons.block),
  ),
  const NormalModel(
    title: 'buvid设置',
    leading: Icon(CustomIcons.identifier_circle),
    onTap: _showBuvidDialog,
  ),
  NormalModel(
    title: '参数与设备指纹说明',
    subtitle: 'build / channel / buvid / fp / UA 各字段含义',
    leading: const Icon(Icons.help_outline),
    onTap: (_, _) => Get.to(() => const ParamsHelpPage()),
  ),
  NormalModel(
    onTap: (context, setState) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('账号模式详情'),
          content: SelectionArea(
            child: SingleChildScrollView(
              child: _getAccountDetail(context),
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: const Text('确认'),
            ),
          ],
        ),
      );
    },
    leading: const Icon(Icons.flag_outlined),
    title: '了解账号模式',
    subtitle: '查看各个账号模式作用的API列表',
  ),
];

Widget _getAccountDetail(BuildContext context) {
  final children = <Widget>[];
  final theme = TextTheme.of(context);
  for (final i in AccountType.values) {
    final url = ApiType.apiTypeSet[i];
    if (url == null) continue;

    children
      ..add(Center(child: Text(i.title, style: theme.titleMedium)))
      ..add(Text(url.join('\n')));
  }
  return Column(
    spacing: 8,
    mainAxisSize: .min,
    crossAxisAlignment: .start,
    children: children,
  );
}

void _showBuvidDialog(BuildContext context, VoidCallback setState) {
  final accounts = [AnonymousAccount(), ...Accounts.account.values];
  final pageContext = context;
  showDialog<void>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return AlertDialog(
        title: const Text('buvid / 设备指纹'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .start,
            children: [
              for (final a in accounts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('mid: ${a.mid}'),
                  subtitle: Text(
                    a.effectiveBuvid,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Get.back();
                    _showAccountBuvidDialog(pageContext, a, setState);
                  },
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: Get.back,
            child: Text(
              '关闭',
              style: TextStyle(color: theme.colorScheme.outline),
            ),
          ),
        ],
      );
    },
  );
}

/// 单个账号的设备标识编辑。
///
/// 字段说明：
/// - buvid：本地推导的 buvid（官方 `buvid_local`）
/// - buvid_remote：服务端下发的 buvid（官方 `buvid_remote`），取自真机 dump
/// - model / radio：fp 前 32 位 = MD5(buvid_remote + model + radio) 的入参，来自真机
/// - fp：留空 = 按官方算法自动生成；手填则原样发送
/// - build / channel：留空 = 用渠道预设（覆盖 App 端推荐请求里的同名字段）
/// - 使用哪个 buvid：默认 remote 优先（与官方 `BuvidHelper.getBuvid()` 一致）
void _showAccountBuvidDialog(
  BuildContext context,
  Account account,
  VoidCallback setState,
) async {
  final buvidCtr = TextEditingController(text: account.buvid);
  final remoteCtr = TextEditingController(text: account.buvidRemote);
  final modelCtr = TextEditingController(text: account.deviceModel);
  final radioCtr = TextEditingController(text: account.radioVersion);
  final fpCtr = TextEditingController(text: account.fpLocal);
  final buildCtr = TextEditingController(text: account.appBuild);
  final channelCtr = TextEditingController(text: account.appChannel);
  final osVerCtr = TextEditingController(text: account.osVer);
  var network = account.network;
  var buvidMode = account.buvidMode;

  final hexFilter = [
    FilteringTextInputFormatter.allow(
      RegExp(r"[a-z\d\-_]+", caseSensitive: false),
    ),
  ];
  final radioFilter = [
    FilteringTextInputFormatter.allow(
      RegExp(r"[a-z\d\-,_]+", caseSensitive: false),
    ),
  ];
  final numFilter = [
    FilteringTextInputFormatter.allow(RegExp(r"\d+")),
  ];

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return StatefulBuilder(
        builder: (context, setLocalState) => AlertDialog(
          title: Text('mid: ${account.mid}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .start,
              children: [
                TextField(
                  controller: buvidCtr,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'buvid',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          buvidCtr.text = LoginUtils.generateBuvid(),
                      iconSize: 24,
                      tooltip: '随机',
                      icon: const Icon(Icons.casino_outlined),
                    ),
                  ),
                  inputFormatters: hexFilter,
                ),
                TextField(
                  controller: remoteCtr,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'buvid_remote',
                    helperText: '官方 buvid_remote（服务端下发）；留空则回落 buvid',
                  ),
                  inputFormatters: hexFilter,
                ),
                TextField(
                  controller: modelCtr,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'model',
                    helperText:
                        'Build.MODEL（fp / UA / device_name 用）；'
                        '留空 = 自动读取真机（当前 ${DeviceEnv.model}）',
                  ),
                  inputFormatters: hexFilter,
                ),
                TextField(
                  controller: radioCtr,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'radio',
                    helperText:
                        'Build.getRadioVersion()，逗号原样保留；'
                        '留空 = 自动读取真机（当前 ${DeviceEnv.radio}）',
                  ),
                  inputFormatters: radioFilter,
                ),
                TextField(
                  controller: fpCtr,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'fp',
                    helperText: '留空自动生成（MD5(buvid_remote+model+radio)+时间戳+随机+校验）',
                    suffixIcon: IconButton(
                      tooltip: '重新生成',
                      iconSize: 24,
                      icon: const Icon(Icons.casino_outlined),
                      onPressed: () {
                        final bv = remoteCtr.text.trim().isNotEmpty
                            ? remoteCtr.text.trim()
                            : buvidCtr.text.trim();
                        final md = modelCtr.text.trim().isEmpty
                            ? DeviceEnv.model
                            : modelCtr.text.trim();
                        final rd = radioCtr.text.trim().isEmpty
                            ? DeviceEnv.radio
                            : radioCtr.text.trim();
                        fpCtr.text = DeviceFp.generate(
                          buvid: bv,
                          model: md,
                          radio: rd,
                        );
                      },
                    ),
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r"[a-f\d]")),
                  ],
                ),
                TextField(
                  controller: buildCtr,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'build',
                    helperText: '留空用渠道预设（如 8430300）',
                  ),
                  inputFormatters: numFilter,
                ),
                TextField(
                  controller: channelCtr,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'channel',
                    helperText: '留空用渠道预设（master）；实测官方直链包也是 master',
                  ),
                  inputFormatters: hexFilter,
                ),
                TextField(
                  controller: osVerCtr,
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: 'osVer',
                    helperText:
                        'UA 里的 Android 版本（Build.VERSION.RELEASE）；'
                        '留空 = 自动读取（当前 ${DeviceEnv.osVer}）',
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r"[\d.]")),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('network', style: theme.textTheme.bodyMedium),
                    const SizedBox(width: 12),
                    DropdownButton<String>(
                      value: network,
                      isDense: true,
                      items: const [
                        DropdownMenuItem(value: '', child: Text('自动')),
                        DropdownMenuItem(value: '2', child: Text('2 (Wi-Fi)')),
                        DropdownMenuItem(value: '1', child: Text('1 (移动数据)')),
                        DropdownMenuItem(value: '0', child: Text('0 (其它/VPN)')),
                      ],
                      onChanged: (v) =>
                          setLocalState(() => network = v ?? ''),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('使用哪个 buvid', style: theme.textTheme.bodyMedium),
                    const SizedBox(width: 12),
                    DropdownButton<int>(
                      value: buvidMode,
                      isDense: true,
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('自动 (remote 优先)')),
                        DropdownMenuItem(value: 1, child: Text('强制 remote')),
                        DropdownMenuItem(value: 2, child: Text('强制 local')),
                      ],
                      onChanged: (v) =>
                          setLocalState(() => buvidMode = v ?? 0),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: Text(
                '取消',
                style: TextStyle(color: theme.colorScheme.outline),
              ),
            ),
            TextButton(
              onPressed: () {
                Get.back();
                account.buvid = buvidCtr.text.trim();
                account.buvidRemote = remoteCtr.text.trim();
                // 留空 = 自动读真机（DeviceEnv.model / radio）
                account.deviceModel = modelCtr.text.trim();
                account.radioVersion = radioCtr.text.trim();
                account.fpLocal = fpCtr.text.trim();
                account.appBuild = buildCtr.text.trim();
                account.appChannel = channelCtr.text.trim();
                account.osVer = osVerCtr.text.trim();
                account.network = network;
                account.buvidMode = buvidMode;
                DeviceFp.invalidate();
                setState();
              },
              child: const Text('确定'),
            ),
          ],
        ),
      );
    },
  );

  buvidCtr.dispose();
  remoteCtr.dispose();
  modelCtr.dispose();
  radioCtr.dispose();
  fpCtr.dispose();
  buildCtr.dispose();
  channelCtr.dispose();
  osVerCtr.dispose();
}
