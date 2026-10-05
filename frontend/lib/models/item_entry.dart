import '../constants/app_constants.dart';

class ItemEntry {
  final String name;
  final String amount;

  const ItemEntry(this.name, this.amount);

  static final amountPattern = RegExp(r'#(\S*)');

  factory ItemEntry.parse(String text) {
    final match = amountPattern.firstMatch(text);
    if (match == null) return ItemEntry(_collapse(text), '');
    final amount = match.group(1)!;
    return ItemEntry(
      _collapse(text.replaceRange(match.start, match.end, ' ')),
      String.fromCharCodes(amount.runes.take(AppConstants.maxAmountLength)),
    );
  }

  static String _collapse(String text) =>
      text.split(RegExp(r'\s+')).where((part) => part.isNotEmpty).join(' ');

  /// Mirrors the server's canonical item name, so a duplicate is caught offline.
  static String canonical(String name) => _collapse(name).toLowerCase();
}
