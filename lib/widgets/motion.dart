import 'package:flutter/material.dart';

/// 系统开启「减少动态效果」时返回 true，所有自写动效都要先问这个。
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// 时长统一入口：减少动效时直接归零。
Duration motionDuration(BuildContext context, int ms) =>
    reduceMotion(context) ? Duration.zero : Duration(milliseconds: ms);

/// 数字滚动。
///
/// 关键：**首次出现直接显示终值**，不从 0 滚上来——否则冷启动会先闪一下
/// ¥0.00，看起来就像「余额是 0」。只有数值变化时才做过渡。
class AnimatedMoney extends StatefulWidget {
  const AnimatedMoney({
    super.key,
    required this.value,
    required this.unit,
    this.style,
    this.placeholder = '—',
  });

  final double? value;
  final String unit;
  final TextStyle? style;
  final String placeholder;

  @override
  State<AnimatedMoney> createState() => _AnimatedMoneyState();
}

class _AnimatedMoneyState extends State<AnimatedMoney> {
  double? _shown;

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    if (v == null) {
      _shown = null;
      return Text(widget.placeholder, style: widget.style);
    }

    final from = _shown;
    _shown = v;

    // 第一次出现、或系统要求减少动效：直接落地，不滚。
    if (from == null || reduceMotion(context)) {
      return Text(_fmt(v), style: widget.style);
    }
    if (from == v) return Text(_fmt(v), style: widget.style);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: from, end: v),
      duration: motionDuration(context, 420),
      curve: Curves.easeOutCubic,
      builder: (_, animated, __) => Text(_fmt(animated), style: widget.style),
    );
  }

  String _fmt(double v) => '${_prefix(widget.unit)}${v.toStringAsFixed(2)}';

  static String _prefix(String unit) =>
      unit == 'CNY' ? '¥' : (unit == 'USD' ? '\$' : '');
}

/// 入场：淡入 + 轻微上移，按 index 错峰。
///
/// 只做一次，列表滚动回来不会重播——反复入场是最廉价的「廉价感」。
class StaggeredIn extends StatefulWidget {
  const StaggeredIn({
    super.key,
    required this.index,
    required this.child,
    this.step = const Duration(milliseconds: 55),
  });

  final int index;
  final Widget child;
  final Duration step;

  @override
  State<StaggeredIn> createState() => _StaggeredInState();
}

class _StaggeredInState extends State<StaggeredIn> {
  bool _shown = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _shown = true;
      return;
    }
    final delay = widget.step * widget.index;
    Future<void>.delayed(delay, () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = motionDuration(context, 240);
    return AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: d,
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _shown ? Offset.zero : const Offset(0, 0.04),
        duration: d,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// 骨架屏：呼吸式明暗，不用模糊（低端机杀手）。
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({super.key, this.height = 72, this.radius = 12});

  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHighest;
    if (reduceMotion(context)) {
      return Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      );
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(base, base.withValues(alpha: 0.45), _c.value),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}