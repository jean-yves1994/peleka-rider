import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Shimmering placeholder box.
class Skeleton extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;
  const Skeleton({super.key, this.width, this.height = 14, this.radius = 8});
  const Skeleton.line({super.key, this.width, this.height = 12}) : radius = 6;
  const Skeleton.circle({super.key, double size = 40})
      : width = size, height = size, radius = 999;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              gradient: LinearGradient(
                begin: Alignment(-1.0 - 2 * t, 0),
                end: Alignment(1.0 - 2 * t, 0),
                colors: const [
                  AppColors.skeletonBase,
                  AppColors.skeletonHighlight,
                  AppColors.skeletonBase,
                ],
                stops: const [0.35, 0.5, 0.65],
              ),
            ),
          );
        },
      );
}

/// Card-shaped skeleton matching the job/offer card layout.
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.cloud),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
          Row(children: [
            Expanded(child: Skeleton.line(width: 120, height: 14)),
            SizedBox(width: 12),
            Skeleton(width: 64, height: 22, radius: 999),
          ]),
          SizedBox(height: 16),
          Row(children: [
            Skeleton.circle(size: 30),
            SizedBox(width: 11),
            Expanded(child: Skeleton.line(height: 11)),
          ]),
          SizedBox(height: 10),
          Row(children: [
            Skeleton.circle(size: 30),
            SizedBox(width: 11),
            Expanded(child: Skeleton.line(width: 160, height: 11)),
          ]),
          SizedBox(height: 16),
          Row(children: [
            Skeleton(width: 70, height: 22, radius: 999),
            SizedBox(width: 8),
            Skeleton(width: 86, height: 22, radius: 999),
            Spacer(),
            Skeleton.line(width: 60, height: 16),
          ]),
        ]),
      );
}

class SkeletonList extends StatelessWidget {
  final int count;
  final EdgeInsetsGeometry padding;
  const SkeletonList({super.key, this.count = 3, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => ListView.separated(
        padding: padding,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => const SkeletonCard(),
      );
}

class SkeletonStats extends StatelessWidget {
  const SkeletonStats({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.cloud),
        ),
        child: Column(children: [
          const Skeleton.line(width: 100, height: 11),
          const SizedBox(height: 12),
          const Skeleton(width: 160, height: 30, radius: 10),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(3, (_) => Column(children: const [
              Skeleton(width: 40, height: 18, radius: 6),
              SizedBox(height: 6),
              Skeleton.line(width: 54, height: 9),
            ])),
          ),
        ]),
      );
}
