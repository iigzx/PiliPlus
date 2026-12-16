import 'package:PiliPlus/common/widgets/stateful_builder.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/rcmd_fresh_type.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/setting/models/model.dart';
import 'package:PiliPlus/pages/setting/widgets/select_dialog.dart';
import 'package:PiliPlus/utils/recommend_filter.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart' hide StatefulBuilder;

List<SettingsModel> get recommendSettings => [
  NormalModel(
    title: '首页推荐来源',
    getSubtitle: () => Pref.rcmdSource.label,
    leading: const Icon(Icons.swap_horiz_outlined),
    onTap: _showRcmdSourceDialog,
  ),
  NormalModel(
    title: '首屏刷新语义',
    getSubtitle: () => Pref.rcmdFreshType.label,
    leading: const Icon(Icons.tune),
    onTap: _showFreshTypeDialog,
  ),
  NormalModel(
    title: 'video_mode',
    getSubtitle: () =>
        '${_optionLabel(_videoModeValues, Pref.videoMode)}'
        ' · 对应官方「首页视频播放模式」：11=自动 / 12=竖屏模式（取流几乎全竖屏短视频）',
    leading: const Icon(Icons.smart_display_outlined),
    onTap: _showVideoModeDialog,
  ),
  NormalModel(
    title: 'inline_sound_cold_state',
    getSubtitle: () =>
        '${_optionLabel(_inlineSoundValues, Pref.inlineSoundColdState)}'
        ' · 对应官方「大卡默认声音（重启后生效）」：1=默认打开 / 2=默认静音',
    leading: const Icon(Icons.volume_up_outlined),
    onTap: _showInlineSoundDialog,
  ),
  NormalModel(
    title: '自定义 feed 参数',
    getSubtitle: () {
      final d = Pref.rcmdDisabledParams;
      return d.isEmpty ? '全部发送' : '已禁用：$d';
    },
    leading: const Icon(Icons.checklist),
    onTap: _showRcmdParamsDialog,
  ),
  NormalModel(
    title: '换推荐内容？',
    subtitle: '实测各开关对推荐内容的影响力排序',
    leading: const Icon(Icons.help_outline),
    onTap: _showRcmdImpactDialog,
  ),
  SwitchModel(
    title: '保留首页推荐刷新',
    subtitle: '下拉刷新时保留上次内容',
    leading: const Icon(Icons.refresh),
    setKey: SettingBoxKey.enableSaveLastData,
    defaultVal: true,
    onChanged: (value) {
      try {
        Get.find<RcmdController>()
          ..enableSaveLastData = value
          ..lastRefreshAt = null;
      } catch (e) {
        if (kDebugMode) debugPrint('$e');
      }
    },
  ),
  SwitchModel(
    title: '显示上次看到位置提示',
    subtitle: '保留上次推荐时，在上次刷新位置显示提示',
    leading: const Icon(Icons.tips_and_updates_outlined),
    setKey: SettingBoxKey.savedRcmdTip,
    defaultVal: true,
    onChanged: (value) {
      try {
        Get.find<RcmdController>()
          ..savedRcmdTip = value
          ..lastRefreshAt = null;
      } catch (e) {
        if (kDebugMode) debugPrint('$e');
      }
    },
  ),
  getVideoFilterSelectModel(
    title: '点赞率',
    suffix: '%',
    key: SettingBoxKey.minLikeRatioForRecommend,
    values: [0, 1, 2, 3, 4],
    onChanged: (value) => RecommendFilter.minLikeRatioForRecommend = value,
    filterScope: 'Web推荐、热门、分区',
  ),
  getBanWordModel(
    title: '标题关键词过滤',
    key: SettingBoxKey.banWordForRecommend,
    onChanged: (value) {
      RecommendFilter.rcmdRegExp = value;
      RecommendFilter.enableFilter = value.pattern.isNotEmpty;
    },
    banScope: '推荐、热门、分区、相关视频',
  ),
  getBanWordModel(
    title: '分区关键词过滤',
    key: SettingBoxKey.banWordForZone,
    onChanged: (value) {
      VideoHttp.zoneRegExp = value;
      VideoHttp.enableFilter = value.pattern.isNotEmpty;
    },
    banScope: 'App推荐、热门、分区',
  ),
  getVideoFilterSelectModel(
    title: '视频时长',
    suffix: 's',
    key: SettingBoxKey.minDurationForRcmd,
    values: [0, 30, 60, 90, 120],
    onChanged: (value) => RecommendFilter.minDurationForRcmd = value,
    filterScope: '推荐、相关视频',
  ),
  getVideoFilterSelectModel(
    title: '播放量',
    key: SettingBoxKey.minPlayForRcmd,
    values: [0, 50, 100, 500, 1000],
    onChanged: (value) => RecommendFilter.minPlayForRcmd = value,
    filterScope: '推荐、热门、分区、相关视频',
  ),
  SwitchModel(
    title: '已关注UP豁免推荐过滤',
    subtitle: '推荐中已关注用户发布的内容不会被过滤',
    leading: const Icon(Icons.favorite_border_outlined),
    setKey: SettingBoxKey.exemptFilterForFollowed,
    defaultVal: true,
    onChanged: (value) => RecommendFilter.exemptFilterForFollowed = value,
  ),
  SwitchModel(
    title: '过滤器也应用于详情页相关视频',
    subtitle: '其它（如热门视频、搜索等）均不受过滤器影响，无法豁免相关视频中的已关注UP',
    leading: const Icon(Icons.explore_outlined),
    setKey: SettingBoxKey.applyFilterToRelatedVideos,
    defaultVal: true,
    onChanged: (value) => RecommendFilter.applyFilterToRelatedVideos = value,
  ),
];

Future<void> _showRcmdSourceDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<RcmdSource>(
    context: context,
    builder: (context) => SelectDialog<RcmdSource>(
      title: '首页推荐来源',
      value: Pref.rcmdSource,
      // 展示顺序与 enum 下标解耦：enum 下标是持久化键，不能为了排序去动它
      values: const [
        RcmdSource.app,
        RcmdSource.intl,
        RcmdSource.hd,
        RcmdSource.web,
        RcmdSource.desktop,
      ].map((e) => (e, e.label)).toList(),
      subtitleBuilder: (context, index, type) {
        switch (type) {
          case RcmdSource.app:
            return const Text(
              '国内主渠道（mobi_app=android），会下发信息流广告与兴趣选择卡，广告在本地过滤',
            );
          case RcmdSource.intl:
            return const Text(
              '国际版渠道（mobi_app=android_i），单列卡片，不下发信息流广告与兴趣选择卡',
            );
          case RcmdSource.hd:
            return const Text(
              'HD 平板渠道（mobi_app=android_hd），单页固定 20 条、几乎无广告、'
              '16:9 封面（内容时长与国内渠道无稳定差异）',
            );
          case RcmdSource.desktop:
            return const Text(
              '沿用公开的网页推荐接口，按哔哩哔哩官方 Windows 客户端'
              '首页实际发送的参数组合请求，不涉及私有接口与设备指纹',
            );
          case RcmdSource.web:
            return null;
        }
      },
    ),
  );
  if (res != null) {
    _switchRcmdSource(res, setState);
  }
}

void _switchRcmdSource(RcmdSource value, VoidCallback setState) {
  // 同步旧键（旧版本只有 app / web 二选一），保证降级后语义一致
  GStorage.setting
      .put(SettingBoxKey.appRcmd, value == RcmdSource.app)
      .whenComplete(setState);
  GStorage.setting.put(SettingBoxKey.rcmdSource, value.index);
  try {
    Get.find<RcmdController>()
      ..rcmdSource = value
      ..lastRefreshAt = null
      // 用 onReload 而不是 onRefresh：切换来源后不应把旧来源的列表
      // 拼到新来源的数据前面（"保留上次内容"只在同一来源内生效）
      ..onReload();
  } catch (e) {
    if (kDebugMode) debugPrint('$e');
  }
  SmartDialog.showToast('已切换为${value.label}');
}

Future<void> _showFreshTypeDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<RcmdFreshType>(
    context: context,
    builder: (context) => SelectDialog<RcmdFreshType>(
      title: '首屏刷新语义',
      value: Pref.rcmdFreshType,
      values: RcmdFreshType.values.map((e) => (e, e.label)).toList(),
      subtitleBuilder: (context, index, type) => switch (type) {
        RcmdFreshType.upstream => const Text(
          'fresh_type 按官方默认（Web 端 4 / 桌面端首屏 0 / App 端不带）',
        ),
        RcmdFreshType.loadMore => const Text(
          'fresh_type=4，更多 3 分钟以内的内容',
        ),
        RcmdFreshType.refresh => const Text(
          'fresh_type=1，更多 20 分钟以上的内容',
        ),
        RcmdFreshType.firstEnter => const Text(
          'fresh_type=0，和官方网页版首屏一致',
        ),
      },
    ),
  );
  if (res != null) {
    _switchFreshType(res, setState);
  }
}

void _switchFreshType(RcmdFreshType value, VoidCallback setState) {
  GStorage.setting
      .put(SettingBoxKey.rcmdFreshType, value.index)
      .whenComplete(setState);
  try {
    Get.find<RcmdController>()
      ..freshType = value
      ..lastRefreshAt = null
      ..onReload();
  } catch (e) {
    if (kDebugMode) debugPrint('$e');
  }
  SmartDialog.showToast('首屏语义：${value.label}');
}

/// 实测得到的「各开关对推荐内容的影响力」说明。
///
/// 这个对话框存在的理由：用户很容易以为「换渠道 = 换内容」，但实测
/// 渠道只影响广告/条数/卡片形态，内容时长差异多数在噪声里。
/// 真正能换内容的是 buvid 和 fresh_type，写清楚能少走弯路。
void _showRcmdImpactDialog(BuildContext context, VoidCallback setState) {
  final rows = [
    (
      '改 buvid',
      '最强',
      '换随机 buvid 后推荐内容明显不同（原来的学习类变少，军事/动物类变多）。'
          '设置 → 隐私设置 → buvid设置，点骰子随机生成',
    ),
    ('首屏刷新语义', '强', '「偏长视频」比「偏短视频」的内容时长约长 2.7 倍'),
    ('换账号', '最强但不可迁移', '推荐池完全按账号隔离，同一个人的两个账号推的内容几乎不重合'),
    ('换渠道', '弱', '只影响广告 / 每页条数 / 卡片形态，内容长短基本不变'),
  ];
  showDialog<void>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return AlertDialog(
        title: const Text('换推荐内容的影响力排序'),
        content: SingleChildScrollView(
          child: Column(
            spacing: 12,
            mainAxisSize: .min,
            crossAxisAlignment: .start,
            children: [
              for (final (name, level, desc) in rows)
                Column(
                  crossAxisAlignment: .start,
                  children: [
                    Row(
                      children: [
                        Text(name, style: theme.textTheme.titleSmall),
                        const SizedBox(width: 8),
                        Text(
                          level,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(desc, style: theme.textTheme.bodySmall),
                  ],
                ),
              const SizedBox(height: 4),
              Text(
                '注意：不能用 buvid 判断「是不是同一个人」——PiliPlus 里它是按账号存的可改字段。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('知道了')),
        ],
      );
    },
  );
}


const _videoModeValues = <(String, String, String)>[
  ('', '不发送', '不传 video_mode（PiliPlus 旧行为）'),
  ('-1', 'MODE_DEFAULT (-1)', '未设置，交给服务端决定（实测 config.video_mode 回落到 1）'),
  ('1', 'MODE_SERVER_AUTO (1)', '服务端下发值：自动（客户端发只回显，不改内容）'),
  ('2', 'MODE_SERVER_STORY (2)', '服务端下发值：竖屏（客户端发只回显，不改内容）'),
  ('11', 'MODE_USER_AUTO (11)', '用户：自动模式'),
  ('12', 'MODE_USER_STORY (12)', '用户：竖屏模式（实测取流几乎全是 vertical_av）'),
];

const _inlineSoundValues = <(String, String, String)>[
  ('', '不发送', '不传 inline_sound_cold_state'),
  ('0', 'MODE_DEFAULT (0)', '未设置（实测服务端不回显 config 字段）'),
  ('1', 'MODE_SERVER_OPEN (1)', '服务端：默认打开（首页大卡出声音）'),
  ('2', 'MODE_SERVER_CLOSE (2)', '服务端：默认静音'),
  ('3', 'MODE_USER_OPEN (3)', '用户：默认打开'),
  ('4', 'MODE_USER_CLOSE (4)', '用户：默认静音'),
];

String _optionLabel(List<(String, String, String)> opts, String v) =>
    opts.firstWhere((e) => e.$1 == v, orElse: () => opts.first).$2;

Future<void> _showVideoModeDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<String>(
    context: context,
    builder: (context) => SelectDialog<String>(
      title: 'video_mode',
      value: Pref.videoMode,
      values: [for (final e in _videoModeValues) (e.$1, e.$2)],
      subtitleBuilder: (context, index, _) =>
          Text(_videoModeValues[index].$3),
    ),
  );
  if (res != null) {
    GStorage.setting.put(SettingBoxKey.videoMode, res).whenComplete(setState);
  }
}

Future<void> _showInlineSoundDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final res = await showDialog<String>(
    context: context,
    builder: (context) => SelectDialog<String>(
      title: 'inline_sound_cold_state',
      value: Pref.inlineSoundColdState,
      values: [for (final e in _inlineSoundValues) (e.$1, e.$2)],
      subtitleBuilder: (context, index, _) =>
          Text(_inlineSoundValues[index].$3),
    ),
  );
  if (res != null) {
    GStorage.setting
        .put(SettingBoxKey.inlineSoundColdState, res)
        .whenComplete(setState);
  }
}

/// 自定义 feed/index 要发送哪些参数：勾选 = 发送；取消 = 不发送（从 query 移除）。
Future<void> _showRcmdParamsDialog(
  BuildContext context,
  VoidCallback setState,
) async {
  final disabled = Pref.rcmdDisabledParams
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toSet();
  final res = await showDialog<Set<String>>(
    context: context,
    builder: (context) {
      final selected = {...disabled};
      return StatefulBuilder(
        builder: (context, setLocalState) => AlertDialog(
          title: const Text('自定义 feed 参数'),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: .min,
                children: [
                  for (final name in VideoHttp.rcmdAppParamNames)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(name),
                      value: !selected.contains(name),
                      onChanged: (v) => setLocalState(() {
                        if (v == true) {
                          selected.remove(name);
                        } else {
                          selected.add(name);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: Get.back,
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(selected),
              child: const Text('确定'),
            ),
          ],
        ),
      );
    },
  );
  if (res != null) {
    GStorage.setting
        .put(SettingBoxKey.rcmdDisabledParams, res.join(','))
        .whenComplete(setState);
  }
}
