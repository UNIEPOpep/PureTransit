import 'package:flutter/material.dart';

import '../../../core/time/clock.dart';
import '../../../design_system/design_system.dart';
import '../refresh/refresh_policy.dart';
import '../refresh/refresh_scheduler.dart';
import '../refresh/refresh_visibility.dart';
import 'tianditu_tile_grid.dart';
import 'tianditu_tile_layer.dart';

/// 只接受已获准叠加在天地图上的透明 XYZ 图源。模板和署名是独立的构建输入，
/// 不复用底图密钥，不含私密凭证。格式校验不能证明授权或实际覆盖范围。
final class TrafficTileSource {
  const TrafficTileSource._(this._template, this.credit);

  final String _template;
  final String credit;

  static final configured = parse(
    const String.fromEnvironment('TRAFFIC_TILE_TEMPLATE'),
    const String.fromEnvironment('TRAFFIC_TILE_CREDIT'),
  );

  static TrafficTileSource? parse(String template, String credit) {
    final text = template.trim();
    final label = credit.trim();
    if (text.isEmpty || label.isEmpty || text.contains(RegExp(r'\s'))) return null;
    var probe = text;
    for (final tag in const ['{z}', '{x}', '{y}', '{minute}']) {
      if (!probe.contains(tag)) return null;
      probe = probe.replaceAll(tag, '1');
    }
    final uri = Uri.tryParse(probe);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        probe.contains(RegExp(r'[{}]')) ||
        !text.startsWith('${uri.scheme}://${uri.authority}/')) {
      return null;
    }
    return TrafficTileSource._(text, label);
  }
}

/// 首个业务覆盖层：按当前相机铺路网，既不读线路也不依赖车辆刷新成功。
class NetworkTrafficLayer extends StatefulWidget {
  const NetworkTrafficLayer({required this.source, this.clock = const SystemClock(), super.key});

  final TrafficTileSource source;
  final Clock clock;

  @override
  State<NetworkTrafficLayer> createState() => _NetworkTrafficLayerState();
}

class _NetworkTrafficLayerState extends State<NetworkTrafficLayer>
    with RefreshVisibility<NetworkTrafficLayer> {
  late final RefreshScheduler _refresh;
  late int _minute;
  bool _failed = false;

  int get _now => widget.clock.now().millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;

  @override
  void initState() {
    super.initState();
    _minute = _now;
    _refresh = RefreshScheduler(
      scene: RefreshScene.networkTraffic,
      visibility: refreshVisibility,
      clock: widget.clock,
      task: () async {
        final next = _now;
        if (next != _minute) {
          setState(() {
            _minute = next;
            _failed = false;
          });
        }
        return true;
      },
    )..start();
  }

  @override
  void dispose() {
    _refresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final minute = _minute;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          TiandituTileGrid(
            urlTemplate: widget.source._template.replaceAll('{minute}', '$minute'),
            subdomains: const [''],
            headers: const {},
            minZoom: mapMinZoom.toInt(),
            maxZoom: mapMaxZoom.toInt(),
            buffer: 0,
            onTileSettled: (failed) {
              // 同一分钟任一瓦片失败就提示。不能拿另一块成功的图片推断全图可用。
              if (mounted && minute == _minute && failed && !_failed) {
                setState(() => _failed = true);
              }
            },
          ),
          if (_failed)
            Positioned(
              top: AppSpacing.sm,
              left: AppSpacing.sm,
              child: Material(
                borderRadius: AppRadiiShape.allMd,
                color: context.colors.surface,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Text('部分或全部路况未加载', style: context.type.caption),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
