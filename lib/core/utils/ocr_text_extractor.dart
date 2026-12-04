/// Extracts expiry date and lot number from raw OCR text.
///
/// Supports common label formats found on warehouse product labels:
/// - `EXP: DD/MM/YYYY`, `EXP DD/MM/YYYY`, `HSD: DD/MM/YYYY`
/// - `LOT: XXXXX`, `Lot No: XXXXX`, `BATCH: XXXXX`
class OcrTextExtractor {
  const OcrTextExtractor._();

  static final _expiryLabel = RegExp(
    r'(?:^|[\s;|])(?:EXP|HSD|Hạn[ \t]+sử[ \t]+dụng)[ \t]*:?[ \t]*'
    r'(\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4})(?!\d)',
    caseSensitive: false,
  );

  static final _lotLabel = RegExp(
    r'(?:^|[\s;|])(?:Số[ \t]+lô|Lô|(?:LOT|BATCH)(?:[ \t]+NO\.?)?)'
    r'(?:[ \t]*:[ \t]*|[ \t]+)([A-Za-z0-9-]{3,20})(?=$|[\s,;|])',
    caseSensitive: false,
  );

  static final _expiryFormat = RegExp(r'^(\d{1,2})([/.-])(\d{1,2})\2(\d{4})$');

  /// Extracts the first expiry date string found in [text].
  ///
  /// Returns `null` if no date pattern is found.
  static String? extractExpiryDate(String text) =>
      _expiryLabel.firstMatch(text)?.group(1);

  /// Validates a reviewed calendar date without normalizing impossible dates.
  static DateTime? parseExpiryDate(String value) {
    final match = _expiryFormat.firstMatch(value.trim());
    if (match == null) return null;
    final day = int.parse(match.group(1)!);
    final month = int.parse(match.group(3)!);
    final year = int.parse(match.group(4)!);
    final date = DateTime.utc(year, month, day);
    return year > 0 &&
            date.year == year &&
            date.month == month &&
            date.day == day
        ? date
        : null;
  }

  /// Extracts the first lot/batch number found in [text].
  ///
  /// Returns `null` if no lot pattern is found.
  static String? extractLotNumber(String text) =>
      _lotLabel.firstMatch(text)?.group(1);

  /// Extracts both expiry date and lot number from [text].
  ///
  /// Returns a record with nullable fields.
  static ({String? expiryDate, String? lotNumber}) extractAll(String text) {
    return (
      expiryDate: extractExpiryDate(text),
      lotNumber: extractLotNumber(text),
    );
  }
}
