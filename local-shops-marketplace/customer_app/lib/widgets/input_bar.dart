import 'package:material_ui/material_ui.dart';

import '../core/design.dart';

/// One way to give a list, with its own colour in the bar.
class InputWay {
  const InputWay({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;

  /// Null while another way is in use.
  final VoidCallback? onTap;

  static const photoColor = Color(0xFFC2410C);
  static const speakColor = Brand.buttonGreen;
  static const typeColor = Color(0xFF1D4ED8);
}

/// Photo, speak and type side by side in one bar.
class InputBar extends StatelessWidget {
  const InputBar({required this.ways, super.key});

  final List<InputWay> ways;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (final (index, way) in ways.indexed) ...[
              if (index > 0)
                const VerticalDivider(width: 1, indent: 14, endIndent: 14),
              Expanded(child: _Way(way: way)),
            ],
          ],
        ),
      ),
    );
  }
}

class _Way extends StatelessWidget {
  const _Way({required this.way});

  final InputWay way;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: way.onTap != null,
    child: InkWell(
      onTap: way.onTap,
      child: Opacity(
        opacity: way.onTap == null ? 0.4 : 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: way.color,
                child: Icon(way.icon, color: Colors.white),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  way.label,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
