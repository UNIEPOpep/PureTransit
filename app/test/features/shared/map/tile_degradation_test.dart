/// 底图降级状态机（`docs/UI-DESIGN.md` §4.1 边界状态）。
///
/// 真机事实（2026-12-10）：WAF 拦包时瓦片是**挂住**，`errorTileCallback` 一次
/// 都没触发，所以「没有任何瓦片落地」必须靠看门狗判失败。但反过来也有一个坑：
/// 看门狗判失败之后，网络一恢复瓦片就画出来了，横幅却还挂着「底图不可用」——
/// 用户看到的是**能看见地图、旁边写着看不了**。
///
/// 这一组测试锁的就是「能恢复」：判失败不是终态。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:puretransit/features/shared/map/tile_degradation.dart';

void main() {
  group('看门狗', () {
    test('一开始不显示降级提示', () {
      expect(TileDegradation().failed, isFalse);
    });

    test('看门狗到期且没有任何瓦片落地 → 判失败', () {
      final TileDegradation state = TileDegradation();
      state.onWatchdog();
      expect(state.failed, isTrue);
    });

    test('已经有瓦片落地后，看门狗即使被调也不能翻成失败', () {
      // 看门狗是「这段时间一块都没来」的判决，不是「慢」的判决。
      final TileDegradation state = TileDegradation();
      state.onTileSettled(loadError: false);
      state.onWatchdog();
      expect(state.failed, isFalse);
    });
  });

  group('瓦片结果', () {
    test('瓦片出错 → 判失败', () {
      final TileDegradation state = TileDegradation();
      state.onTileSettled(loadError: true);
      expect(state.failed, isTrue);
    });

    test('瓦片成功 → 不判失败', () {
      final TileDegradation state = TileDegradation();
      state.onTileSettled(loadError: false);
      expect(state.failed, isFalse);
    });

    test('成功过的瓦片算「有结果」，看门狗不该再判失败', () {
      final TileDegradation state = TileDegradation();
      state.onTileSettled(loadError: false);
      expect(state.sawAnyTile, isTrue);
    });
  });

  group('恢复', () {
    test('看门狗判失败后，瓦片真的画出来了 → 撤回降级提示', () {
      // 这条是本组的重点。真机截图里底图已经出图、横幅还挂着，就是这个分支
      // 从来没被走过：判失败之后没有任何代码把 failed 改回 false。
      final TileDegradation state = TileDegradation();
      state.onWatchdog();
      expect(state.failed, isTrue);

      state.onTileSettled(loadError: false);
      expect(state.failed, isFalse, reason: '能看见地图就不该再说看不了');
    });

    test('判失败后继续失败，保持失败态', () {
      final TileDegradation state = TileDegradation();
      state.onWatchdog();
      state.onTileSettled(loadError: true);
      expect(state.failed, isTrue);
    });

    test('恢复之后又全部失败 → 重新判失败', () {
      // 不能因为「曾经成功过」就永久乐观：中途断网仍然要如实提示。
      final TileDegradation state = TileDegradation();
      state.onTileSettled(loadError: true);
      state.onTileSettled(loadError: false);
      expect(state.failed, isFalse);

      state.onTileSettled(loadError: true);
      expect(state.failed, isTrue);
    });

    test('恢复后看门狗不再参与判定（已有过成功）', () {
      final TileDegradation state = TileDegradation();
      state.onWatchdog();
      state.onTileSettled(loadError: false);
      state.onWatchdog();
      expect(state.failed, isFalse);
    });
  });
}
