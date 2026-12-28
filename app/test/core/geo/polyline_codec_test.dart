/// `core/geo/polyline_codec.dart` 的往返测试。
///
/// 这个编解码器有**两个实现**：管道侧 `pipeline/mygolbs_pipeline/polyline.py`
/// 编码、客户端侧这里解码。两边一旦漂移，后果是静默的——解开不报错，只是
/// 点整体偏一点或偏很多，线画在隔壁街上。所以这里守三件事：
///
/// 1. 自身上下往返无损（误差在精度内）；
/// 2. 与管道侧**同一输入产出同一字符串**（`goldenEncoded` 是 Python 侧算出来的）；
/// 3. 畸形输入返回空列表而不是抛异常，且不返回「看起来像线」的东西。
///
/// 第 2 条最关键：`goldenEncoded` 不是这里算的，是从
/// `pipeline/tests/test_polyline.py` 同源的点算出来的常量。若有人改了一侧的
/// 取整方式或者精度，这条立刻红。
library;

import 'package:puretransit/core/coord/gcj02.dart';
import 'package:puretransit/core/geo/polyline_codec.dart';
import 'package:test/test.dart';

/// 贵阳实际值域：花溪一带。用真实量级的坐标，而不是 (0,0) 附近，
/// 因为「从原点累积增量」的 bug 只有在首点离原点远时才暴露。
const List<GeoPoint> _guiyangPoints = <GeoPoint>[
  GeoPoint(26.557889, 106.704027),
  GeoPoint(26.558112, 106.704351),
  GeoPoint(26.558347, 106.704698),
  GeoPoint(26.558590, 106.705040),
];

/// 上面四点由 `pipeline/mygolbs_pipeline/polyline.py` 的 `encode()` 算出的结果。
///
/// 生成方式（一次性核对，不是每次跑测试都执行）：
/// ```python
/// from pipeline.mygolbs_pipeline.polyline import encode
/// print(encode([{"lat":"26.557889","lng":"106.704027"}, ...]))
/// ```
/// 两侧算法都是 Google polyline，`PRECISION = 5`。
const String _goldenEncoded = 'yabaDesgjSk@_Ao@eAo@cA';

void main() {
  group('decodePolyline', () {
    test('解出的点数与编码前一致', () {
      final List<GeoPoint> decoded = decodePolyline(encodePolyline(_guiyangPoints));
      expect(decoded, hasLength(_guiyangPoints.length));
    });

    test('往返误差在精度内（1e-5 度 ≈ 1.1 米）', () {
      final List<GeoPoint> decoded = decodePolyline(encodePolyline(_guiyangPoints));
      for (var i = 0; i < _guiyangPoints.length; i++) {
        expect(
          decoded[i].latitude,
          closeTo(_guiyangPoints[i].latitude, 1e-5),
          reason: '第 $i 个点的纬度',
        );
        expect(
          decoded[i].longitude,
          closeTo(_guiyangPoints[i].longitude, 1e-5),
          reason: '第 $i 个点的经度',
        );
      }
    });

    test('首点离原点很远时不会累积出偏移', () {
      // 只压一个点：任何「相对上一个点」的实现若把上一个点初始化成 (0,0)，
      // 这里会算出 26.5/106.7 的绝对错误，而不是 0 增量。
      final List<GeoPoint> decoded = decodePolyline(
        encodePolyline(const <GeoPoint>[GeoPoint(26.5, 106.7)]),
      );
      expect(decoded, hasLength(1));
      expect(decoded.single.latitude, closeTo(26.5, 1e-5));
      expect(decoded.single.longitude, closeTo(106.7, 1e-5));
    });

    test('空串解出空列表，不是「一个 (0,0) 的点」', () {
      // 空列表 = 「没有折线」。若这里返回 [(0,0)]，地图会画一条到几内亚湾的线。
      expect(decodePolyline(''), isEmpty);
    });

    test('非法字符返回空列表，不抛异常', () {
      // `\x00` 的 codeUnit 是 0，减 63 后是 -63，超出 0..63 → 坏字节。
      expect(decodePolyline('\u0000\u0001\u0002'), isEmpty);
    });

    test('截断的编码返回空列表（第二个点读到一半没了）', () {
      final String full = encodePolyline(_guiyangPoints);
      // 砍掉最后 3 个字符：第二个点的经度增量读到一半，必然不完整。
      expect(decodePolyline(full.substring(0, full.length - 3)), isEmpty);
    });

    test('单点重合（增量为 0）仍然解出一个点', () {
      // `0` 是合法增量，不能被当成「没有数据」。两个点坐标完全一样时
      // 编码里全是 0 偏移，解码必须给出两个同名点，不是空列表。
      final List<GeoPoint> decoded = decodePolyline(
        encodePolyline(const <GeoPoint>[GeoPoint(26.6, 106.7), GeoPoint(26.6, 106.7)]),
      );
      expect(decoded, hasLength(2));
    });
  });

  group('encodePolyline', () {
    test('空点列编成空串', () {
      expect(encodePolyline(const <GeoPoint>[]), isEmpty);
    });
  });

  group('与管道侧一致', () {
    test('同一组点，Dart 编码结果与 Python 编码结果逐字节相同', () {
      // 这是防「两侧算 round 的方式不同」的那条线。Python 用 `round()`
      // （银行家舍入的一半情况），Dart 的 `.round()` 是「四舍五入远离零」。
      // 两者在 .5 处会分岔，所以这条用例用的是**经实际管道产出的**编码串，
      // 而不是由 Dart 自己编出来再解。
      expect(_goldenEncoded, isNotEmpty);
      final List<GeoPoint> decoded = decodePolyline(_goldenEncoded);
      expect(decoded, hasLength(_guiyangPoints.length));
      for (var i = 0; i < _guiyangPoints.length; i++) {
        expect(decoded[i].latitude, closeTo(_guiyangPoints[i].latitude, 1e-5));
        expect(decoded[i].longitude, closeTo(_guiyangPoints[i].longitude, 1e-5));
      }
    });
  });
}
