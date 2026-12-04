/// Suppresses repeated camera frames until the same label has been out of
/// view for a full interval. Deliberate manual counts bypass this filter.
class BatchBarcodeDebounce {
  final _lastSeen = <String, Duration>{};

  bool accept(String code, Duration elapsed) {
    final previous = _lastSeen[code];
    _lastSeen[code] = elapsed;
    return previous == null ||
        elapsed - previous >= const Duration(milliseconds: 1200);
  }

  void reset() => _lastSeen.clear();
}
