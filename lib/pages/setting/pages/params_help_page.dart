import 'package:material_ui/material_ui.dart';

/// 「参数与设备指纹说明」：把 buvid / fp / build / channel / UA 各字段的
/// 含义与官方取值集中写在一页里，供设置页随时查阅。
class ParamsHelpPage extends StatelessWidget {
  const ParamsHelpPage({super.key});

  static const _sections = <(String, String)>[
    (
      '1. 请求的身份由哪些东西组成',
      'App 端请求（如首页推荐的 /x/v2/feed/index）带两处身份：\n'
          '• query 参数：mobi_app、build、channel、device_name、statistics…\n'
          '• 请求头：User-Agent、buvid、fp_local、fp_remote、session_id、app-key…\n'
          '两边的 build / channel / mobi_app / model 应是同一个值（同一份配置派生）。\n'
          '「参数里 build=9220300、UA 里 build/8430300」这种同一请求两套版本号最容易被识别出异常。',
    ),
    (
      '2. build（versionCode）与版本名',
      'build 是 Android 的 versionCode，由版本名推导：\n'
          '  major*1000000 + minor*10000 + 300 + patch*100\n'
          '例：9.22.0 → 9220300；9.23.0 有 9230100 / 9230200 / 9230300；9.24.0 → 9240300。\n'
          '同一版本号有多个 build（后两位是构建号）时，版本名只看 major.minor。\n\n'
          '由 build 派生（本应用自动计算）：\n'
          '• 版本名（version）→ 9.22.0\n'
          '• UA 里的 BiliDroid/<ver>、build/<build>\n'
          '• statistics 里的 "version":"9.22.0"\n'
          '• innerVer：9.x 粉版 = build + 10（9220300 → 9220310）；HD 版 = build 本身；'
          '8.91.1 按位数不同：64 位 = build+10（8911110），32 位 = build（8911100）',
    ),
    (
      '3. channel（分发渠道）',
      'channel 是安装包的分发渠道字符串，不是「官方/非官方」的标识，也不等于 mobi_app。\n'
          '清数据后实测的取值：\n'
          '• master — 官方主包 / 官网直链包（9.24 直链、HD 2.0.1、8.91.1 32 位均为此值）\n'
          '• oppo_tv.danmaku.bili_20200623 — OPPO 渠道包（6.56 一加/魅族定制包实测也是此值）\n'
          '• bili — 仅在旧抓包出现过一次，清数据后未能复现\n'
          '• 各厂商预装包（小米/华为/vivo/荣耀/三星/一加/魅族…）各有自己的渠道串\n'
          '注意：channel 首次启动写入 environment_prefs（channel_id），覆盖安装不会变，\n'
          '测包必须清数据。留空 = 默认 master。影响推荐流内容的是 mobi_app，channel 是否影响未验证。',
    ),
    (
      '4. mobi_app（渠道线，决定内容）',
      'mobi_app 才是真正的「渠道」（Manifest 的 MOBI_APP meta-data），服务端据此做功能/内容裁剪：\n'
          '• android — 国内粉版：9 条 + 广告 + 兴趣选择卡\n'
          '• android_i — 国际版：0 广告、无兴趣卡、单列\n'
          '• android_b — 概念版（蓝版）\n'
          '• android_hd — HD 平板版：单页固定 20 条、0 广告\n'
          '实测：feed/index 返回什么内容只由 mobi_app 决定，与 appkey / UA 无关。',
    ),
    (
      '5. buvid（local / remote）',
      '• buvid（buvid_local）：客户端本地生成的 37 位串（X开头 + 前缀 + MD5…），重装不变。\n'
          '• buvid_remote：服务端在首次启动时通过 POST /x/polymer/buvid/get 下发，重装也不变。\n'
          '• 请求头 buvid 官方取「有 remote 用 remote，空则回落 local」；\n'
          '  本应用提供三档：自动 (remote 优先) / 强制 remote / 强制 local。\n'
          '• buvid 参与服务端推荐分桶，改 buvid 会换一批推荐内容。',
    ),
    (
      '6. fp（fp_local / fp_remote）',
      '官方设备指纹，64 位小写 hex：\n'
          '  MD5(buvid + model + radio)   // 32 位，前 32 位\n'
          '  + yyyyMMddHHmmss             // 14 位（24 小时制）\n'
          '  + 16 位随机 hex               // 8 字节\n'
          '  + 2 位校验                    // 前 62 位按字节求和 % 256\n'
          '官方生成一次后持久复用；请求头 fp_local 和 fp_remote 发同一个值。\n'
          'model = Build.MODEL（如 RMX6688），radio = Build.getRadioVersion()（逗号原样）。\n'
          '两者留空时自动读取真机（device_info_plus / 原生 Build.getRadioVersion()），也可手填覆盖。\n'
          '改 buvid / model / radio 后，旧的 fp 前 32 位会与新参数对不上，建议点 fp 旁的骰子重算。\n'
          '留空 = 每次按当前参数自动生成。\n\n'
          'session_id：4 字节随机 → 8 位 hex，每个进程启动生成一次，与 fp 无关。',
    ),
    (
      '7. User-Agent 每一段',
      'Mozilla/5.0 BiliDroid/9.22.0 (bbcallen@gmail.com) 9.22.0 os/android\n'
          'model/RMX6688 mobi_app/android build/9220300 channel/bili\n'
          'innerVer/9220310 osVer/16 network/0\n\n'
          '• BiliDroid/<ver>：客户端版本名（9.x 在邮箱后还会重复一次版本名）\n'
          '• model/<MODEL>：Build.MODEL，与 device_name 参数一致\n'
          '• mobi_app / build / channel / innerVer：同上\n'
          '• osVer：Android 版本 Build.VERSION.RELEASE（Android 16 → 16）\n'
          '• network：网络类型 2=Wi-Fi，1=移动数据，0=其它（VPN/以太网/无网）\n'
          '本应用默认自动读取设备的 osVer 与当前网络类型，账号里可手填覆盖。\n'
          '注：HD 2.5.1 的 UA 没有邮箱后重复的版本名，innerVer 也等于 build；'
          '8.91.1 有重复版本名，innerVer 随位数不同（64 位 +10 / 32 位 +0）。',
    ),
    (
      '8. 推荐流自定义参数',
      '• video_mode（官方「首页视频播放模式」）：\n'
          '  -1 未设置（服务端定）；1/2 服务端下发 自动/竖屏；\n'
          '  11 用户自动；12 用户竖屏模式（实测取流几乎全是竖屏短视频）\n'
          '• inline_sound_cold_state（官方「大卡默认声音（重启后生效）」）：\n'
          '  0 未设置；1 服务端开；2 服务端关；3 用户开；4 用户关\n'
          '• fresh_type：首屏刷新语义；留空 = App 端不发（与官方一致）\n'
          '• 自定义 feed 参数：可在「推荐流设置」里逐项勾选是否发送\n'
          '这两项只在 App 渠道（mobi_app=android）生效。',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('参数与设备指纹说明')),
      body: SelectionArea(
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          itemCount: _sections.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final (title, body) = _sections[index];
            return Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      body,
                      style: theme.textTheme.bodySmall?.copyWith(
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
