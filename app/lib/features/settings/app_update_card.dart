import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../design_system/design_system.dart' hide Size;
import '../../design_system/design_system.dart' as ds show Size;
import '../../domain/repositories/app_update_port.dart';
import '../shared/app_update_controller.dart';

class AppUpdateCard extends StatelessWidget {
  const AppUpdateCard({super.key, required this.controller});
  final AppUpdateController controller;

  String _size(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).toStringAsFixed(1)} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final target = c.release;
        final progress = c.progress;
        final status = switch (c.phase) {
          UpdatePhase.idle => '尚未检查',
          UpdatePhase.checking => '正在检查应用更新…',
          UpdatePhase.current => '当前应用已是最新版本',
          UpdatePhase.available => '有新版本可用',
          UpdatePhase.downloading => '正在下载安装包…',
          UpdatePhase.verifying => '正在校验并提交系统安装，请按系统提示确认…',
          UpdatePhase.ready => '安装包已下载，可继续安装',
          UpdatePhase.permission => '请在系统设置中允许问津净途安装应用，返回后继续。',
          UpdatePhase.requested => '已提交安装，请重新打开应用确认版本。',
          UpdatePhase.cancelled => '安装已取消，可再次安装，无需重新下载。',
          UpdatePhase.failed => c.failure?.message ?? '操作未完成，请重试',
        };
        return BusCard(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('当前版本 ${c.installed ?? kAppVersion}', style: context.type.body),
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text('自动检查应用更新', style: context.type.body),
                  subtitle: Text('打开应用时每天最多检查一次，不自动下载。', style: context.type.caption),
                  value: c.automatic,
                  onChanged: c.canToggle ? c.setAutomatic : null,
                ),
              ),
              if (c.preferenceError case final message?)
                BusBanner(message: message, tone: Tone.warn),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.md),
              if (target != null) ...[
                Text('新版本 ${target.version} · ${_size(target.size)}', style: context.type.title),
                if (target.notes case final text?)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(text, style: context.type.body),
                  ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Semantics(liveRegion: true, child: Text(status, style: context.type.body)),
              if (c.phase == UpdatePhase.downloading && target != null) ...[
                const SizedBox(height: AppSpacing.sm),
                LinearProgressIndicator(value: (progress?.received ?? 0) / target.size),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${progress?.source == AppUpdateSource.github ? 'GitHub' : '主站'} · ${_size(progress?.received ?? 0)} / ${_size(target.size)} · ${((progress?.received ?? 0) * 100 / target.size).floor()}%',
                  style: context.type.caption,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  if (c.phase == UpdatePhase.downloading)
                    BusButton(
                      label: '取消下载',
                      onPressed: c.cancel,
                      variant: Variant.outlined,
                      size: ds.Size.small,
                    )
                  else if (c.phase == UpdatePhase.permission)
                    BusButton(label: '去授权', onPressed: c.authorize, size: ds.Size.small)
                  else if (c.phase == UpdatePhase.cancelled || c.phase == UpdatePhase.ready)
                    BusButton(label: '再次安装', onPressed: c.install, size: ds.Size.small)
                  else if (target != null && !c.busy && c.phase != UpdatePhase.requested)
                    BusButton(
                      label: c.phase == UpdatePhase.failed ? '重新下载' : '下载更新',
                      onPressed: c.download,
                      size: ds.Size.small,
                    ),
                  if (c.phase != UpdatePhase.downloading && c.phase != UpdatePhase.verifying)
                    BusButton(
                      label: c.phase == UpdatePhase.failed ? '重新检查' : '检查应用更新',
                      variant: Variant.outlined,
                      size: ds.Size.small,
                      loading: c.phase == UpdatePhase.checking,
                      onPressed: c.busy ? null : () => c.check(automatic: false),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
