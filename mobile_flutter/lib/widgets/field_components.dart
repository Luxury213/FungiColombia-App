import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Símbolo vectorial propio. La misma geometría vive en assets/brand/symbol.svg.
class FungiMark extends StatelessWidget {
  const FungiMark({super.key, this.size = 40, this.color = AppTheme.forest});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _FungiPainter(color)),
    ),
  );
}

class _FungiPainter extends CustomPainter {
  const _FungiPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final paint = Paint()..color = color;
    canvas.drawPath(
      Path()
        ..moveTo(16, 49)
        ..cubicTo(19, 6, 81, 6, 84, 49)
        ..quadraticBezierTo(50, 60, 16, 49)
        ..close(),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(43, 61)
        ..lineTo(57, 61)
        ..lineTo(60, 84)
        ..quadraticBezierTo(50, 89, 40, 84)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _FungiPainter oldDelegate) =>
      oldDelegate.color != color;
}

class FieldPage extends StatelessWidget {
  const FieldPage({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    bottom: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: child,
      ),
    ),
  );
}

class FieldHeading extends StatelessWidget {
  const FieldHeading({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
  });
  final String eyebrow;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        eyebrow,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: AppTheme.forest),
      ),
      const SizedBox(height: 8),
      Text(title, style: Theme.of(context).textTheme.headlineLarge),
      const SizedBox(height: 10),
      Text(
        description,
        style: Theme.of(context).textTheme.bodyLarge
            ?.copyWith(color: AppTheme.muted),
      ),
    ],
  );
}

class FieldNotice extends StatelessWidget {
  const FieldNotice({
    super.key,
    required this.title,
    required this.message,
    this.danger = false,
    this.icon = Icons.info_outline,
  });
  final String title;
  final String message;
  final bool danger;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppTheme.warning : AppTheme.forest;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: danger ? AppTheme.warningLight : AppTheme.mist,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: danger ? AppTheme.warning : AppTheme.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(color: AppTheme.ink, height: 1.45),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class FieldBadge extends StatelessWidget {
  const FieldBadge({
    super.key,
    required this.label,
    this.danger = false,
    this.icon,
  });
  final String label;
  final bool danger;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: danger ? AppTheme.warningLight : AppTheme.mist,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: 16,
            color: danger ? AppTheme.warning : AppTheme.forest,
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: danger ? AppTheme.warning : AppTheme.forest,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ),
      ],
    ),
  );
}

class FieldEmpty extends StatelessWidget {
  const FieldEmpty({
    super.key,
    required this.title,
    required this.message,
    this.action,
  });
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: AppTheme.mist,
            shape: BoxShape.circle,
          ),
          child: const FungiMark(size: 52),
        ),
        const SizedBox(height: 20),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.muted, height: 1.5),
        ),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    ),
  );
}
