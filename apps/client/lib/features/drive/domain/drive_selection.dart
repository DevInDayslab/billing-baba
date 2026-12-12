/// Which items are selected, with Ctrl and Shift clicking as on a desktop.
class DriveSelection {
  const DriveSelection([this.ids = const {}, this.anchor]);

  final Set<String> ids;

  /// Where a Shift click measures from.
  final String? anchor;

  DriveSelection tap(
    String id,
    List<String> visible, {
    bool ctrl = false,
    bool shift = false,
  }) {
    if (shift) {
      final from = anchor == null ? -1 : visible.indexOf(anchor!);
      final to = visible.indexOf(id);
      if (from >= 0 && to >= 0) {
        final start = from < to ? from : to;
        final end = from < to ? to : from;
        return DriveSelection(
          visible.sublist(start, end + 1).toSet(),
          anchor,
        );
      }
    }
    if (ctrl) {
      final next = {...ids};
      if (!next.remove(id)) next.add(id);
      return DriveSelection(next, id);
    }
    return DriveSelection({id}, id);
  }

  DriveSelection all(List<String> visible) =>
      DriveSelection(visible.toSet(), anchor);
}
