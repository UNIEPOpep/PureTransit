import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_info.dart';
import '../../design_system/design_system.dart';
import '../shared/project_actions.dart';

/// 仅在进入关于页时读取一次。预览与复制共用一份白名单文本，不转储平台返回值。
class AboutPage extends StatefulWidget {
  const AboutPage({required this.activePackVersion, super.key});

  final String? activePackVersion;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  late final _runtime = appChannel.invokeMapMethod<String, String>('runtimeInfo');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: SafeArea(
        child: FutureBuilder<Map<String, String>?>(
          future: _runtime,
          builder: (context, snapshot) {
            final info = snapshot.data;
            // 兼容旧平台通道返回的“版本名+内部版本码”，二者不合并展示。
            final version = info?['version']?.split('+').first ?? '$kAppVersion（内置版本）';
            final loading = snapshot.connectionState != ConnectionState.done;
            final preview = [
              '$kAppName $version',
              if (info == null)
                '系统与设备信息暂不可用'
              else ...[
                '系统：Android ${info['android'] ?? '未知'}（API ${info['api'] ?? '未知'}）',
                '设备：${info['brand'] ?? '未知'} ${info['model'] ?? '未知'}',
                '架构：${info['abi'] ?? '未知'}',
              ],
              '离线包：${widget.activePackVersion ?? '尚未安装'}',
            ].join('\n');
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: AppSpacing.pageHorizontalFor(MediaQuery.sizeOf(context).width),
                vertical: AppSpacing.lg,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('$kAppName · PureTransit', style: context.type.cityTitle),
                      const SizedBox(height: AppSpacing.xs),
                      Text(loading ? '正在读取版本…' : '版本 $version', style: context.type.caption),
                      const SizedBox(height: AppSpacing.xl),
                      const _AuthorCard(),
                      const SizedBox(height: AppSpacing.xl),
                      Semantics(header: true, child: Text('运行环境', style: context.type.title)),
                      const SizedBox(height: AppSpacing.md),
                      BusCard(
                        body: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(loading ? '正在读取…' : preview, style: context.type.body),
                            const SizedBox(height: AppSpacing.md),
                            BusButton(
                              label: '复制运行环境',
                              variant: Variant.outlined,
                              expand: true,
                              onPressed: loading
                                  ? null
                                  : () => copyText(context, preview, '运行环境已复制'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      _Licenses(version: version),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        '公交信息来自掌上公交与离线统计包，地图瓦片来自天地图。'
                        '本项目为个人项目，与掌上公交、车来了、贵阳公交运营企业及贵阳市大数据局均无隶属或授权关系。',
                        style: context.type.caption,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AuthorCard extends StatelessWidget {
  const _AuthorCard();

  @override
  Widget build(BuildContext context) {
    return BusCard(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BusPressable(
            semanticLabel: '作者 UNIEPO，@${GitHubPage.author.path}，An OIer & Maker，打开 GitHub 主页',
            excludeSemantics: true,
            onTap: () => openGitHub(context, GitHubPage.author),
            child: Row(
              children: [
                ClipOval(
                  child: Image.asset(
                    'assets/uniepopep.png',
                    width: AppSizes.minTouchTarget,
                    height: AppSizes.minTouchTarget,
                    fit: BoxFit.cover,
                    semanticLabel: 'UNIEPO 的 GitHub 头像',
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: AppSpacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('UNIEPO', style: context.type.bodyStrong),
                          Text(
                            '@${GitHubPage.author.path}',
                            style: context.type.body.copyWith(color: context.colors.ink),
                          ),
                        ],
                      ),
                      Text('An OIer & Maker', style: context.type.caption),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('如果你支持问津净途纯净无广告，欢迎在 GitHub 给个 Star。', style: context.type.body),
          const SizedBox(height: AppSpacing.md),
          BusButton(
            label: '查看 GitHub 仓库',
            expand: true,
            onPressed: () => openGitHub(context, GitHubPage.repository),
          ),
        ],
      ),
    );
  }
}

class _Licenses extends StatelessWidget {
  const _Licenses({required this.version});
  final String version;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text('许可证', style: context.type.title)),
        const SizedBox(height: AppSpacing.sm),
        Text('原创代码与文档 · BY-NC-SA-NCA 1.0', style: context.type.bodyStrong),
        const SizedBox(height: AppSpacing.xs),
        Text('署名、非商业性使用、相同方式共享；排除 Claude 与 Anthropic。第三方材料另依各自许可。', style: context.type.caption),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            BusButton(
              label: '查看项目许可证',
              variant: Variant.text,
              onPressed: () => _showProjectLicense(context),
            ),
            BusButton(
              label: '第三方开源许可',
              variant: Variant.text,
              onPressed: () => showLicensePage(
                context: context,
                applicationName: kAppName,
                applicationVersion: version,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _showProjectLicense(BuildContext context) async {
    final license = rootBundle.loadString('assets/project_license.txt');
    await BusSheet.show<void>(
      context,
      builder: (ctx) => FutureBuilder<String>(
        future: license,
        builder: (ctx, snapshot) {
          if (snapshot.hasError) {
            return const BusEmpty(title: '无法读取项目许可证', description: '请检查安装包是否完整');
          }
          final text = snapshot.data;
          if (text == null) return const Center(child: CircularProgressIndicator());
          final paragraphs = text.replaceAll('\r\n', '\n').trim().split('\n\n');
          return ListView.builder(
            padding: const EdgeInsets.all(AppSpacing.lg),
            itemCount: paragraphs.length,
            itemBuilder: (context, index) {
              final paragraph = paragraphs[index];
              final heading = paragraph.startsWith('#') || index == 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Text(
                  paragraph
                      .replaceFirst(RegExp(r'^#+ '), '')
                      .replaceAll('**', '')
                      .replaceAll('`', ''),
                  style: heading ? context.type.bodyStrong : context.type.body,
                ),
              );
            },
          );
        },
      ),
    );
  }
}
