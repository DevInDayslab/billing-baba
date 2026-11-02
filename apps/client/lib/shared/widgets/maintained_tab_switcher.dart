import 'package:flutter/material.dart';

/// Shows one tab at a time while keeping offstage tabs mounted.
///
/// Unlike [AnimatedSwitcher], hidden children stay in the tree with preserved
/// state (and text field focus/selection), but only the visible tab affects
/// layout height.
class MaintainedTabSwitcher extends StatelessWidget {
  const MaintainedTabSwitcher({
    required this.activeIndex,
    required this.children,
    super.key,
  });

  final int activeIndex;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }
    final index = activeIndex.clamp(0, children.length - 1);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++)
          Visibility(
            visible: i == index,
            maintainState: true,
            maintainAnimation: true,
            child: children[i],
          ),
      ],
    );
  }
}
