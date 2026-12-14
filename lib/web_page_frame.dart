import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Keep the Android layout unchanged; on the web provide a readable, framed
/// workspace instead of stretching phone-sized controls across the viewport.
class WebPageFrame extends StatelessWidget {
  const WebPageFrame({super.key, required this.child, this.maxWidth = 1100, this.enabled = kIsWeb});
  final Widget child;
  final double maxWidth;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < 700) return child;
      final scheme = Theme.of(context).colorScheme;
      return ColoredBox(
        color: scheme.surface,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Container(
                width: double.infinity,
                height: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  border: Border.all(color: scheme.outlineVariant),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Theme(
                  data: Theme.of(context).copyWith(
                    scaffoldBackgroundColor: scheme.surfaceContainer,
                    appBarTheme: Theme.of(context).appBarTheme.copyWith(
                      backgroundColor: scheme.surfaceContainer,
                      centerTitle: false,
                    ),
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

extension ResponsiveWebPage on Scaffold {
  Widget webFrame({double maxWidth = 1100}) => WebPageFrame(maxWidth: maxWidth, child: this);
}
