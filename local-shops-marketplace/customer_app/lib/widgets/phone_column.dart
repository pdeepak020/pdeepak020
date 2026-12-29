import 'package:material_ui/material_ui.dart';

const _columnWidth = 480.0;

/// Shows the phone app in a browser window: one column, from top to bottom.
class PhoneColumn extends StatelessWidget {
  const PhoneColumn({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width <= 600) return child;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: isDark ? const Color(0xFF050B08) : const Color(0xFFDCEBE0),
      child: Center(
        child: SizedBox(
          width: _columnWidth,
          height: media.size.height,
          // Pages lay out for the column, not for the browser window.
          child: MediaQuery(
            data: media.copyWith(size: Size(_columnWidth, media.size.height)),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
