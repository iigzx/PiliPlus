import 'package:PiliPlus/common/widgets/custom_icon.dart';
import 'package:PiliPlus/common/widgets/stateful_builder.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/api_type.dart';
import 'package:PiliPlus/utils/app_identity.dart';
import 'package:PiliPlus/utils/device_fp.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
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
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('App 版本 / 渠道（全局）'),
                subtitle: Text(
                  'build ${AppIdentity.build} · ${AppIdentity.version} · channel ${AppIdentity.channel}',
                  style: theme.textTheme.bodySmall,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Get.back();
                  _showAppIdentityDialog(pageContext, setState);
                },
              ),
              const Divider(height: 8),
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
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'model',
                    helperText: 'Build.MODEL，fp 计算用（大写）',
                  ),
                  inputFormatters: hexFilter,
                ),
                TextField(
                  controller: radioCtr,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'radio',
                    helperText: 'Build.getRadioVersion()，逗号原样保留',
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
                            ? DeviceFp.defaultModel
                            : modelCtr.text.trim();
                        final rd = radioCtr.text.trim().isEmpty
                            ? DeviceFp.defaultRadio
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
                account.deviceModel = modelCtr.text.trim().isEmpty
                    ? DeviceFp.defaultModel
                    : modelCtr.text.trim();
                account.radioVersion = radioCtr.text.trim().isEmpty
                    ? DeviceFp.defaultRadio
                    : radioCtr.text.trim();
                account.buvidMode = buvidMode;
                // 手填的 fp：若前 32 位与当前 buvid/model/radio 对不上，说明
                // 参数改过了，丢弃让 effectiveFp 自动重新生成
                final fp = fpCtr.text.trim();
                if (fp.isNotEmpty &&
                    fp.length == 64 &&
                    fp.startsWith(
                      DeviceFp.generate(
                        buvid: account.effectiveBuvid,
                        model: account.deviceModel,
                        radio: account.radioVersion,
                      ).substring(0, 32),
                    )) {
                  account.fpLocal = fp;
                } else if (fp.isEmpty) {
                  account.fpLocal = '';
                } else {
                  account.fpLocal = '';
                }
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
}

/// 全局的客户端版本伪装：build(versionCode) + channel(分发渠道)。
///
/// 这两项同时作用于 App 端请求的 `build`/`channel` 参数、`User-Agent`
/// 以及 `statistics` 里的 version —— 改一处，全局生效。
void _showAppIdentityDialog(BuildContext context, VoidCallback setState) async {
  final buildCtr = TextEditingController(text: Pref.appBuild);
  final channelCtr = TextEditingController(text: Pref.appChannel);

  final buildFilter = [
    FilteringTextInputFormatter.allow(RegExp(r"\d+")),
  ];
  final textFilter = [
    FilteringTextInputFormatter.allow(
      RegExp(r"[a-z\d\-_]+", caseSensitive: false),
    ),
  ];

  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return AlertDialog(
        title: const Text('App 版本 / 渠道'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .start,
            children: [
              TextField(
                controller: buildCtr,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'build',
                  helperText: '留空 = 默认 8430300；填 9220300 即 9.22.0',
                ),
                inputFormatters: buildFilter,
              ),
              TextField(
                controller: channelCtr,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'channel',
                  helperText: '官方包为 bili；留空 = 默认 master',
                ),
                inputFormatters: textFilter,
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
              GStorage.setting.put(SettingBoxKey.appBuild, buildCtr.text.trim());
              GStorage.setting.put(
                SettingBoxKey.appChannel,
                channelCtr.text.trim(),
              );
              setState();
            },
            child: const Text('确定'),
          ),
        ],
      );
    },
  );

  buildCtr.dispose();
  channelCtr.dispose();
}
