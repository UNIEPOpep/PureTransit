/// 可排序列表。`docs/UI-DESIGN.md` §6.3。
///
/// 这一层不重新实现拖拽，而是把 `ReorderableListView` 包成**收藏页需要的
/// 形状**：
///
/// - 长按 400ms 才拿起（默认是立即），因为列表项本身可点，立即拿起会
///   让「想点开」变成「拖走」。
/// - 每一项都生成读屏自定义操作「置顶 / 上移 / 下移」。**这是无障碍的硬
///   要求**：拖拽手势对读屏用户完全不可用，没有这三个动作，收藏顺序在
///   读屏下就是不可编辑的。
/// - 分隔线由调用方给 `divider(index)`，因为分隔线不该画在拿起的那一项下面。
library;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme/theme_context.dart';
import '../tokens/spacing.dart';
import '../tokens/strokes.dart';

/// 可排序列表。
class BusReorderableList<T extends Object> extends StatefulWidget {
  const BusReorderableList({
    required this.items,
    required this.itemKey,
    required this.onReorder,
    required this.itemBuilder,
    this.divider,
    this.dragDivider,
    this.liftDelay = const Duration(milliseconds: 400),
    this.padding = EdgeInsets.zero,
    this.onMoveToTop,
    this.onLongPressItem,
    this.dragSlopDp = 8,
    this.semanticLabelOf,
    this.header,
    this.shrinkWrap = false,
    this.physics,
    super.key,
  });

  /// 数据。
  final List<T> items;

  /// 每项的稳定标识。**必须稳定**：用下标做 key 会让拖拽后状态错位。
  final String Function(T) itemKey;

  /// 重排回调。`newIndex` 是**移动完成后的最终下标**（不是 Flutter 旧的
  /// 「移除前」语义），调用方直接 `removeAt(old); insert(new, item)` 即可。
  final void Function(int oldIndex, int newIndex) onReorder;

  /// 构建单行。
  final Widget Function(BuildContext, T, int) itemBuilder;

  /// 第 `index` 项之后的分隔线。`null` 表示不画。
  final Widget Function(int index)? divider;

  /// 拖动中的分隔线。`null` 时拖动中仍用 [divider]。
  ///
  /// 为什么需要单独一份：`docs/UI-DESIGN.md` §4.1 的「第 2 个槽位下方出现
  /// 虚线分隔和 caption『以上显示在首屏』」只在**拖动中**出现。若直接改
  /// [divider]，松手后要等一次整表重建才能恢复，中间会闪一帧。
  final Widget Function(int index)? dragDivider;

  /// 长按多久才拿起。
  final Duration liftDelay;

  /// 列表内边距。
  final EdgeInsets padding;

  /// 「置顶」动作。`null` 时不提供该读屏动作。
  final void Function(int index)? onMoveToTop;

  /// 长按拿起后**几乎没移动**（位移 < [dragSlopDp]）就松手的回调。
  ///
  /// 这一支是操作表的入口（§4.1「长按后几乎没移动就松手：弹出操作表」）。
  /// `null` 时这一支什么也不做 —— 那种情况下拖拽只是「拿起来又放下」，
  /// 列表恢复原样。
  final void Function(int index)? onLongPressItem;

  /// 「几乎没移动」的阈值（dp）。§4.1 写的是 8dp。
  final double dragSlopDp;

  /// 读屏标签。**默认回退到 `itemKey`，所以那样的话 `itemKey` 必须是
  /// 人话**——`itemKey` 若返回内部标识（`FavoriteKey(...)`、UUID），
  /// TalkBack 会把整串念出来。凡是 key 不可读的调用方都必须显式给这个。
  final String Function(T)? semanticLabelOf;

  /// 列表头（不参与排序）。
  final Widget? header;

  /// 是否按内容收缩。嵌在别的滚动容器里时必须为 `true`，
  /// 否则外层给它无界高度，`ReorderableListView` 会抛
  /// 「Vertical viewport was given unbounded height」。
  final bool shrinkWrap;

  /// 滚动物理。`shrinkWrap: true` 时通常要配 `NeverScrollableScrollPhysics`。
  final ScrollPhysics? physics;

  @override
  State<BusReorderableList<T>> createState() => _BusReorderableListState<T>();
}

class _BusReorderableListState<T extends Object> extends State<BusReorderableList<T>> {
  /// 拖动中。只用于切换 [BusReorderableList.dragDivider]。
  bool _dragging = false;

  /// 正被拿起的下标。`null` 表示当前没有拖拽。
  int? _dragIndex;

  /// 指针按下位置（全局坐标）。
  Offset? _downPosition;

  /// 按下后经历过的最大位移（像素）。
  ///
  /// 记**最大**而不是「松手时与起点的距离」：拖出去再拖回起点，松手时距离
  /// 也是 0，但用户明明做了一次拖动，不该弹操作表。
  double _maxMoved = 0;

  void _onPointerDown(PointerDownEvent event) {
    _downPosition = event.position;
    _maxMoved = 0;
  }

  void _onPointerMove(PointerMoveEvent event) {
    final Offset? down = _downPosition;
    if (down == null) return;
    final double moved = (event.position - down).distance;
    if (moved > _maxMoved) _maxMoved = moved;
  }

  void _onPointerUp(PointerUpEvent event) {
    final Offset? down = _downPosition;
    final int? index = _dragIndex;
    final double moved = _maxMoved;
    _downPosition = null;
    _dragIndex = null;
    _maxMoved = 0;
    if (down == null || index == null) return;
    final void Function(int)? onLongPressItem = widget.onLongPressItem;
    if (onLongPressItem == null) return;
    // dp → 物理像素。用 `devicePixelRatioOf` 而不是假设 3.0。
    final double slop = widget.dragSlopDp * MediaQuery.devicePixelRatioOf(context);
    if (moved > slop) return;
    onLongPressItem(index);
  }

  void _onCancel() {
    _downPosition = null;
    _dragIndex = null;
    _maxMoved = 0;
  }

  @override
  Widget build(BuildContext context) {
    final Widget Function(int)? dragDivider = widget.dragDivider;
    final Widget Function(int)? divider = widget.divider;
    return Listener(
      // 用 `Listener` 而不是再加一层手势：拖拽识别器已经在竞争，多一层
      // `GestureDetector` 会和它抢指针，长按拿起就时灵时不灵。
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: (_) => _onCancel(),
      child: ReorderableListView.builder(
        padding: widget.padding,
        header: widget.header,
        shrinkWrap: widget.shrinkWrap,
        physics: widget.physics,
        itemCount: widget.items.length,
        // 不用默认手柄：默认手柄在桌面端是「抓住即拖」，在移动端才是长按。
        // 收藏页两端都要「长按拿起」，所以自己包 DelayedDragStartListener。
        buildDefaultDragHandles: false,
        onReorderStart: (int index) {
          _dragIndex = index;
          if (dragDivider == null) return;
          setState(() => _dragging = true);
        },
        onReorderEnd: (int index) {
          if (!_dragging) return;
          setState(() => _dragging = false);
        },
        // 用 `onReorderItem`（v3.41 起）而不是已废弃的 `onReorder`：它已经把
        // 「向下移动时 newIndex 要减 1」这件事做掉了，我们才能对外承诺
        // 「newIndex 就是最终下标」。
        onReorderItem: (int oldIndex, int newIndex) {
          if (oldIndex == newIndex) return;
          widget.onReorder(oldIndex, newIndex);
        },
        proxyDecorator: (Widget child, int index, Animation<double> animation) {
          // 拿起时给一点抬升感：阴影 + 轻微缩放。减弱动画时不做缩放。
          final bool reduced = context.motion.isReduced;
          return AnimatedBuilder(
            animation: animation,
            builder: (BuildContext context, Widget? child) {
              final double t = Curves.easeOut.transform(animation.value);
              return Transform.scale(
                scale: reduced ? 1 : 1 + 0.02 * t,
                child: Material(
                  color: context.colors.surfaceRaised,
                  elevation: 4 * t,
                  shadowColor: context.colors.scrim,
                  child: child,
                ),
              );
            },
            child: child,
          );
        },
        itemBuilder: (BuildContext context, int index) {
          final T item = widget.items[index];
          final String id = widget.itemKey(item);
          final String label = widget.semanticLabelOf?.call(item) ?? id;

          Widget row = widget.itemBuilder(context, item, index);
          final Widget? line = _dragging && dragDivider != null
              ? dragDivider(index)
              : (divider != null ? divider(index) : null);
          if (line != null && index < widget.items.length - 1) {
            row = Column(mainAxisSize: MainAxisSize.min, children: <Widget>[row, line]);
          }

          return KeyedSubtree(
            key: ValueKey<String>(id),
            child: Semantics(
              label: label,
              container: true,
              customSemanticsActions: _actionsFor(index),
              child: ReorderableDelayedDragStartListener(index: index, enabled: true, child: row),
            ),
          );
        },
      ),
    );
  }

  Map<CustomSemanticsAction, VoidCallback> _actionsFor(int index) {
    final Map<CustomSemanticsAction, VoidCallback> actions =
        <CustomSemanticsAction, VoidCallback>{};

    if (widget.onMoveToTop != null && index > 0) {
      actions[const CustomSemanticsAction(label: '置顶')] = () {
        widget.onReorder(index, 0);
        widget.onMoveToTop!(index);
      };
    }
    if (index > 0) {
      actions[const CustomSemanticsAction(label: '上移')] = () {
        widget.onReorder(index, index - 1);
      };
    }
    if (index < widget.items.length - 1) {
      actions[const CustomSemanticsAction(label: '下移')] = () {
        widget.onReorder(index, index + 1);
      };
    }
    return actions;
  }
}

/// 收藏行常用的分隔线（与列表行缩进一致）。
class BusListDivider extends StatelessWidget {
  const BusListDivider({this.indent = 0, super.key});

  /// 左缩进。
  final double indent;

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: AppStrokes.hairline,
      thickness: AppStrokes.hairline,
      color: context.colors.borderSubtle,
      indent: indent,
    );
  }
}

/// 虚线分隔 + caption，用于「以上显示在首屏」这类分区说明。
///
/// 为什么是一整块而不是「虚线 + 下面另放一行字」：§4.1 要求它在拖动中随
/// 拖拽手势一起出现/消失。分成两个 widget 由调用方拼时，两半的显隐时机
/// 很容易写岔，出现「虚线还在、字没了」。
class BusDashedCaptionDivider extends StatelessWidget {
  const BusDashedCaptionDivider({required this.caption, this.indent = 0, super.key});

  /// 说明文字。
  final String caption;

  /// 左缩进。
  final double indent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: indent, top: AppSpacing.xs, bottom: AppSpacing.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // 用一排短段而不是 `Divider`：`Divider` 只有实线，画不出设计里
          // 的分段虚线；用 `LayoutBuilder` 按可用宽度铺，避免写死段数。
          SizedBox(
            height: AppStrokes.hairline,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                const double dashWidth = 4;
                const double gapWidth = 3;
                final int count = (constraints.maxWidth / (dashWidth + gapWidth)).floor();
                return Row(
                  children: <Widget>[
                    for (var i = 0; i < count; i += 1)
                      Container(
                        width: dashWidth,
                        height: AppStrokes.hairline,
                        margin: const EdgeInsets.only(right: gapWidth),
                        color: context.colors.borderSubtle,
                      ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(caption, style: context.type.caption),
          ),
        ],
      ),
    );
  }
}
