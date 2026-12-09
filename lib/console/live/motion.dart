import 'dart:math' as math;

import 'package:flutter/physics.dart';

/// Material 3 motion springs, as damping ratio and stiffness (mass 1), from Compose Material 3's
/// motion tokens (`StandardMotionTokens`, `ExpressiveMotionTokens`).
///
/// Spatial springs move position, size and shape (glyph morphs, the drill zoom, sheets opening);
/// the Expressive ones overshoot a little. Effects springs move colour and opacity and never
/// overshoot. Where a spring cannot drive a property, the baseline token database's emphasized
/// easing and durations stand in.
class MotionSpring {
  const MotionSpring(this.ratio, this.stiffness);

  final double ratio;
  final double stiffness;

  SpringDescription get description => SpringDescription.withDampingRatio(mass: 1, stiffness: stiffness, ratio: ratio);

  /// Expressive spatial: fast 0.6/800 (status morphs), default 0.8/380 (zoom, sheets),
  /// slow 0.8/200 (the deploy ribbon).
  static const MotionSpring spatialFast = MotionSpring(0.6, 800);
  static const MotionSpring spatial = MotionSpring(0.8, 380);
  static const MotionSpring spatialSlow = MotionSpring(0.8, 200);

  /// Standard spatial: fast 0.9/1400, default 0.9/700, slow 0.9/300.
  static const MotionSpring standardFast = MotionSpring(0.9, 1400);
  static const MotionSpring standard = MotionSpring(0.9, 700);
  static const MotionSpring standardSlow = MotionSpring(0.9, 300);

  /// Effects (colour, opacity), the same in both schemes: fast 1/3800, default 1/1600, slow 1/800.
  static const MotionSpring effectsFast = MotionSpring(1, 3800);
  static const MotionSpring effects = MotionSpring(1, 1600);
  static const MotionSpring effectsSlow = MotionSpring(1, 800);
}

/// One value moving toward its target on a spring, stepped by a clock.
class SpringValue {
  SpringValue(this.value) : target = value;

  double value;
  double velocity = 0;
  double target;

  bool get settled => (value - target).abs() < 1e-3 && velocity.abs() < 1e-3;

  /// Moves the value `dt` seconds toward `to` (or the current target) and returns it.
  double step(double dt, MotionSpring spring, {double? to}) {
    if (to != null) target = to;
    if (settled) {
      value = target;
      velocity = 0;
      return value;
    }
    final double damping = 2 * spring.ratio * math.sqrt(spring.stiffness);
    final int n = math.max(1, (dt / 0.004).ceil());
    final double h = dt / n;
    for (int i = 0; i < n; i++) {
      final double a = -spring.stiffness * (value - target) - damping * velocity;
      velocity += a * h;
      value += velocity * h;
    }
    return value;
  }

  /// Jumps to the target with no motion (reduced motion).
  void snap(double to) {
    value = target = to;
    velocity = 0;
  }
}

/// Springs by name: each glyph's status morph, a field's highlight, a sheet.
class SpringBag {
  final Map<String, SpringValue> _springs = {};

  double step(String key, double target, double dt, MotionSpring spring, {bool snap = false}) {
    final SpringValue s = _springs.putIfAbsent(key, () => SpringValue(target));
    if (snap) {
      s.snap(target);
      return target;
    }
    return s.step(dt, spring, to: target);
  }

  bool get settled => _springs.values.every((s) => s.settled);

  void clear() => _springs.clear();
}
