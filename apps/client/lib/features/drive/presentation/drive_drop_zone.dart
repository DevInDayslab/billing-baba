import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

/// Accepts files and folders dragged in from the computer.
class DriveDropZone extends StatefulWidget {
  const DriveDropZone({
    required this.enabled,
    required this.onPaths,
    required this.child,
    super.key,
  });

  final bool enabled;
  final ValueChanged<List<String>> onPaths;
  final Widget child;

  @override
  State<DriveDropZone> createState() => _DriveDropZoneState();
}

class _DriveDropZoneState extends State<DriveDropZone> {
  bool _over = false;

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return DropTarget(
      onDragEntered: (_) => setState(() => _over = true),
      onDragExited: (_) => setState(() => _over = false),
      onDragDone: (details) {
        setState(() => _over = false);
        // Ignore drops while a dialog or another screen is on top.
        if (ModalRoute.of(context)?.isCurrent == false) return;
        widget.onPaths([for (final f in details.files) f.path]);
      },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: _over ? Border.all(color: AppColors.primary, width: 2) : null,
          color: _over ? AppColors.primary.withValues(alpha: 0.05) : null,
        ),
        child: widget.child,
      ),
    );
  }
}
