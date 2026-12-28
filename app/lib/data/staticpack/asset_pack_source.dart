/// 从 APK 内置的 assets 读静态包（ADR-0013 阶段一）。
///
/// ## 为什么内置包也要验签
///
/// 直觉上「包是我自己打进 APK 的，不用验」，但 APK 是二进制：任何人都能解包、
/// 换掉 `assets/` 里的字节、重签名后分发。内置包跳过验签，等于把 ADR-0010 与
/// T5.2 的全部工作作废，同时给「改装版 App 里塞进一个恶意包」开了门。
///
/// 代价只有一次本地 Ed25519 验签（微秒级）和几十毫秒的 SHA-256，而且只在
/// 「本机版本比内置包旧」时才跑。详见 `docs/adr/0013-builtin-static-pack.md`。
///
/// ## 为什么单独一个类
///
/// [PackSource] 是纯接口（`data/staticpack/pack_verifier.dart`），本文件是它在
/// Flutter 资源系统上的实现。把它放在 `data/` 而不是 `features/`，是因为
/// 「资源路径 → 字节」是数据获取，不是界面职责（R3）。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart' show AssetBundle, ByteData, CachingAssetBundle, rootBundle;

import 'pack_verifier.dart';

/// 内置包在 assets 里的根路径。
///
/// 末尾带 `/`，拼上 manifest 里的相对路径就是完整 key。管道产出的
/// `data-dist/v1/` 原样拷进 `app/assets/staticpack/v1/`，所以两边结构一致。
const String builtinPackRoot = 'assets/staticpack/v1/';

/// 内置包 manifest 的 asset key。
const String builtinManifestAsset = '${builtinPackRoot}manifest.json';

/// 从 [AssetBundle] 读包内容。
///
/// 默认用 [rootBundle]；测试注入 `TestAssetBundle` 或
/// `MemoryAssetBundle` 即可在没有 Flutter 资源管线的环境里跑。
final class AssetPackSource implements PackSource {
  AssetPackSource({AssetBundle? bundle, this.root = builtinPackRoot})
    : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  /// assets 里的包根目录，末尾带 `/`。
  final String root;

  @override
  Future<Uint8List?> read(String path) async {
    try {
      final ByteData data = await _bundle.load('$root$path');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } on FlutterError {
      // `AssetBundle.load` 在 key 不存在时抛 FlutterError（不是返回 null）。
      // 这里把「没有这个文件」如实转成 null —— 与 [PackSource.read] 的契约
      // 一致，交给 `verifyPack` 判 `PACK_FILE_MISSING`。**不能**返回空字节：
      // 那会让一个缺失的文件看起来像「大小为 0 的合法文件」。
      return null;
    }
  }

  /// 这个 assets 路径下有没有 manifest。
  ///
  /// 用 `loadString` 而不是 `load`：前者在 key 缺失时同样抛 FlutterError，
  /// 但我们只关心「有没有」，不需要字节。
  Future<bool> hasManifest() async {
    try {
      await _bundle.load('${root}manifest.json');
      return true;
    } on FlutterError {
      return false;
    }
  }
}

/// 内存里的 [AssetBundle]，只用于测试。
///
/// `flutter test` 默认 **不会** 加载真实 assets（除 `pubspec.yaml` 声明的
/// 之外还要 `TestWidgetsFlutterBinding`），所以「读 assets」这件事必须能注入。
/// 这个类让测试既能验「正常读到」，也能验「key 不存在时返 null」。
final class MemoryAssetBundle extends CachingAssetBundle {
  MemoryAssetBundle(Map<String, List<int>> entries)
    : _entries = <String, Uint8List>{
        for (final MapEntry<String, List<int>> entry in entries.entries)
          entry.key: Uint8List.fromList(entry.value),
      };

  final Map<String, Uint8List> _entries;

  @override
  Future<ByteData> load(String key) async {
    final Uint8List? bytes = _entries[key];
    if (bytes == null) {
      throw FlutterError('找不到资源：$key');
    }
    return ByteData.sublistView(bytes);
  }

  /// 便于断言：这个 bundle 里登记了哪些 key。
  Iterable<String> get keys => _entries.keys;
}

/// 把字符串内容包成 [MemoryAssetBundle] 的便捷构造（测试常用）。
MemoryAssetBundle memoryAssetBundleOf(Map<String, String> textEntries) =>
    MemoryAssetBundle(<String, List<int>>{
      for (final MapEntry<String, String> entry in textEntries.entries)
        entry.key: utf8.encode(entry.value),
    });
