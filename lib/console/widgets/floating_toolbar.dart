import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/estate_theme.dart';

/// A Material 3 floating toolbar (m3.material.io/components/toolbars): a pill of icon buttons
/// that floats over content, vertical by default, with an optional thin divider between groups.
///
/// The sizes are Material's own tokens (material-components-android, `floatingtoolbar`
/// tokens.xml, styles.xml and FloatingToolbar.md); see the constants. Colour is the **standard**
/// scheme only: the container is `surfaceContainer`, the content `onSurfaceVariant`, and a
/// selected toggle or a button whose menu is open takes `secondaryContainer` /
/// `onSecondaryContainer`. The vibrant scheme (`primaryContainer`) is not offered: the console's
/// primary is the alert red, and selection is drawn in ink.
///
/// Children are [FloatingToolbarButton]s (or anything 48 dp across, such as a `MenuAnchor`
/// whose builder returns one) and [FloatingToolbarDivider]s.
class FloatingToolbar extends StatelessWidget {
  const FloatingToolbar({super.key, required this.children, this.axis = Axis.vertical, this.semanticLabel});

  final List<Widget> children;

  /// Vertical (a column, 64 dp wide) or horizontal (a row, 64 dp high).
  final Axis axis;

  /// What the group is, for assistive technology ("Map zoom").
  final String? semanticLabel;

  /// `m3_comp_toolbar_floating_vertical_container_width` (the horizontal toolbar's
  /// `…_horizontal_container_height`): 64 dp across.
  static const double containerExtent = 64;

  /// `m3_comp_toolbar_floating_vertical_container_leading_space` and `…_trailing_space`: 8 dp,
  /// on all four sides.
  static const double containerPadding = 8;

  /// `m3_comp_toolbar_floating_vertical_container_elevation` = level 3, which is 6 dp.
  static const double containerElevation = 6;

  /// The icon buttons: the 48 dp column left by the padding (64 − 2 × 8), the small round shape,
  /// 24 dp icons.
  static const double buttonSize = containerExtent - 2 * containerPadding;
  static const double iconSize = 24;

  /// Between two items along the toolbar.
  static const double itemSpace = 4;

  /// The axis of the nearest toolbar (vertical outside one).
  static Axis axisOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_ToolbarAxis>()?.axis ?? Axis.vertical;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool vertical = axis == Axis.vertical;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: Material(
        type: MaterialType.canvas,
        color: scheme.surfaceContainer,
        shape: EstateShape.cardBorder,
        elevation: containerElevation,
        shadowColor: scheme.shadow,
        surfaceTintColor: Colors.transparent,
        child: SizedBox(
          width: vertical ? containerExtent : null,
          height: vertical ? null : containerExtent,
          child: Padding(
            padding: const EdgeInsets.all(containerPadding),
            child: IconTheme.merge(
              data: IconThemeData(color: scheme.onSurfaceVariant, size: iconSize),
              child: _ToolbarAxis(
                axis: axis,
                child: Flex(
                  direction: axis,
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  spacing: itemSpace,
                  children: children,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolbarAxis extends InheritedWidget {
  const _ToolbarAxis({required this.axis, required super.child});
  final Axis axis;

  @override
  bool updateShouldNotify(_ToolbarAxis old) => axis != old.axis;
}

/// A thin line between two groups of a [FloatingToolbar], across the toolbar's axis.
class FloatingToolbarDivider extends StatelessWidget {
  const FloatingToolbarDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final Color color = Theme.of(context).colorScheme.outlineVariant;
    const double indent = 8;
    return FloatingToolbar.axisOf(context) == Axis.vertical
        ? SizedBox(width: FloatingToolbar.buttonSize, child: Divider(height: 9, thickness: 1, indent: indent, endIndent: indent, color: color))
        : SizedBox(height: FloatingToolbar.buttonSize, child: VerticalDivider(width: 9, thickness: 1, indent: indent, endIndent: indent, color: color));
  }
}

/// An icon button in a [FloatingToolbar]: 48 dp, round, the icon in `onSurfaceVariant`.
///
/// [selected] makes it a toggle (null = a plain action); [expanded] makes it a menu's trigger
/// (null = it opens no menu). Either one on draws the M3 selected style, `secondaryContainer`
/// under `onSecondaryContainer`, and [selectedIcon] when given. Never `primary`.
///
/// [badge]: null = none, '' = a small dot, anything else = a label ("2"). The badge is drawn
/// in ink, not in `error`: the console keeps red for alerts. Say what the badge means in the
/// [tooltip] too, which is also the button's semantics label.
///
/// In a vertical toolbar the tooltip opens beside the toolbar (right of it when it fits, else
/// left), vertically centred on the button, so it never covers the next button; in a horizontal
/// one it opens below, as usual.
class FloatingToolbarButton extends StatelessWidget {
  const FloatingToolbarButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onPressed,
    this.selected,
    this.expanded,
    this.selectedIcon,
    this.badge,
    this.focusNode,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool? selected;
  final bool? expanded;
  final IconData? selectedIcon;
  final String? badge;
  final FocusNode? focusNode;

  /// A vertical toolbar's tooltip: past the toolbar's edge (the button sits [FloatingToolbar.
  /// containerPadding] inside it) and 4 dp more, to the right when it fits in the overlay, else
  /// to the left; centred on the button.
  static Offset beside(TooltipPositionContext c) {
    const double gap = FloatingToolbar.containerPadding + 4;
    final double half = c.targetSize.width / 2;
    final double right = c.target.dx + half + gap;
    final double left = c.target.dx - half - gap - c.tooltipSize.width;
    final double x = right + c.tooltipSize.width <= c.overlaySize.width ? right : math.max(0, left);
    final double y = (c.target.dy - c.tooltipSize.height / 2).clamp(0, math.max(0, c.overlaySize.height - c.tooltipSize.height));
    return Offset(x, y);
  }

  /// Whether the button draws the selected style.
  bool get on => (selected ?? false) || (expanded ?? false);

  /// The button's style for [scheme]: the selected style when [on].
  static ButtonStyle styleFor(ColorScheme scheme, {required bool on}) {
    final Color content = on ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    final Color disabled = scheme.onSurface.withValues(alpha: 0.38);
    return ButtonStyle(
      fixedSize: const WidgetStatePropertyAll(Size.square(FloatingToolbar.buttonSize)),
      minimumSize: const WidgetStatePropertyAll(Size.square(FloatingToolbar.buttonSize)),
      maximumSize: const WidgetStatePropertyAll(Size.square(FloatingToolbar.buttonSize)),
      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      iconSize: const WidgetStatePropertyAll(FloatingToolbar.iconSize),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      shape: const WidgetStatePropertyAll(EstateShape.controlBorder),
      backgroundColor: WidgetStateProperty.resolveWith((states) => on && !states.contains(WidgetState.disabled) ? scheme.secondaryContainer : Colors.transparent),
      foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? disabled : content),
      iconColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? disabled : content),
      overlayColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.pressed)) return content.withValues(alpha: 0.10);
        if (states.contains(WidgetState.hovered)) return content.withValues(alpha: 0.08);
        if (states.contains(WidgetState.focused)) return content.withValues(alpha: 0.10);
        return null;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final IconData shown = on && selectedIcon != null ? selectedIcon! : icon;
    Widget glyph = Icon(shown);
    if (badge != null) {
      glyph = Badge(
        label: badge!.isEmpty ? null : Text(badge!),
        backgroundColor: scheme.onSurface,
        textColor: scheme.surface,
        child: glyph,
      );
    }
    // A menu's trigger says whether its menu is open. One node for the button: its tooltip (the
    // label), its states and the expanded flag merge into it.
    if (expanded != null) glyph = Semantics(expanded: expanded, child: glyph);
    return MergeSemantics(
      child: Tooltip(
        message: tooltip,
        positionDelegate: FloatingToolbar.axisOf(context) == Axis.vertical ? beside : null,
        child: IconButton(
          onPressed: onPressed,
          focusNode: focusNode,
          isSelected: selected,
          style: styleFor(scheme, on: on),
          icon: glyph,
        ),
      ),
    );
  }
}
