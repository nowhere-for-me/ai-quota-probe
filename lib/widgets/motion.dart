import 'package:flutter/material.dart';

/// 系统开启「减少动态效果」时返回 true，所有自写动效都要先问这个。
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// 时长统一入口：减少动效时直接归零。
Duration motionDuration(BuildContext context, int ms) =>
    reduceMotion(context) ? Duration.zero : Duration(milliseconds: ms);

/// 数字滚动。值变化时从旧值过渡到新值，不闪。
class AnimatedMoney extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final v = value;
    if (v == null) return Text(placeholder, style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: v),
      duration: motionDuration(context, 420),
      curve: Curves.easeOutCubic,
      builder: (_, animated, __) =>
          Text('${_prefix(unit)}${animated.toStringAsFixed(2)}', style: style),
    );
  }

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