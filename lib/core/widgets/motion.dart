import 'dart:async';
import 'package:flutter/material.dart';

/// Scales its child down slightly while pressed.
class Pressable extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;

  const Pressable({super.key, required this.onTap, required this.child});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      child: AnimatedScale(
        scale: _down ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Fades and slides its child up when first built; [index] staggers siblings.
class FadeSlideIn extends StatefulWidget {
  final int index;
  final Widget child;

  const FadeSlideIn({super.key, this.index = 0, required this.child});

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
  );
  Timer? _delay;

  @override
  void initState() {
    super.initState();
    // Cap the stagger so long lists don't make the tail wait.
    final ms = widget.index.clamp(0, 8) * 50;
    if (ms == 0) {
      _c.forward();
    } else {
      _delay = Timer(Duration(milliseconds: ms), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(_curve),
        child: widget.child,
      ),
    );
  }
}

/// Counts up from 0 on first build, and between values afterwards.
class CountUp extends StatelessWidget {
  final int value;
  final Widget Function(int value) builder;

  const CountUp({super.key, required this.value, required this.builder});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => builder(v),
    );
  }
}

/// IndexedStack that cross-fades between children. Children are built the
/// first time they are selected (so their entrance animations play when
/// first seen) and kept alive afterwards.
class FadeIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget Function()> children;

  const FadeIndexedStack({
    super.key,
    required this.index,
    required this.children,
  });

  @override
  State<FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<FadeIndexedStack> {
  final Set<int> _visited = {};
  // Pages whose tickers must keep running: the current one plus any still fading out.
  // Disabling the outgoing page's ticker immediately freezes its fade-out mid-way and
  // leaves a stale page painted over the new one.
  final Set<int> _ticking = {};

  @override
  void didUpdateWidget(FadeIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _ticking.add(old.index);
  }

  @override
  Widget build(BuildContext context) {
    _visited.add(widget.index);
    _ticking.add(widget.index);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          if (_visited.contains(i))
            IgnorePointer(
              ignoring: i != widget.index,
              child: TickerMode(
                enabled: _ticking.contains(i),
                child: AnimatedOpacity(
                  opacity: i == widget.index ? 1 : 0,
                  onEnd: () {
                    if (i != widget.index && _ticking.remove(i))
                      setState(() {});
                  },
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  child: AnimatedSlide(
                    offset: i == widget.index
                        ? Offset.zero
                        : const Offset(0, 0.015),
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                    child: widget.children[i](),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
