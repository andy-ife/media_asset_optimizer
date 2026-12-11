import 'dart:convert';

/// Helpers for formatting JSON strings.
extension StringJsonFormatter on String {
  /// Returns this string formatted as indented JSON.
  ///
  /// [indent] is used for each indentation level (defaults to two spaces).
  /// If this string is not valid JSON, it is returned unchanged.
  String formatJson({String indent = '  '}) {
    try {
      return JsonEncoder.withIndent(indent).convert(jsonDecode(this));
    } on FormatException {
      return this;
    }
  }
}

extension DoubleStorageFormatter on double {
  /// Converts a double value representing bytes into a human-readable string
  /// with 'b', 'MB', or 'GB' appended as appropriate.
  String toStorageString() {
    // Handle negative values or exactly 0 bytes
    if (this <= 0) return '0 b';

    const int gb = 1000 * 1000 * 1000;
    const int mb = 1000 * 1000;
    const int kb = 1000;

    if (this >= gb) {
      double value = this / gb;
      return '${value.toStringAsFixed(1)} GB';
    } else if (this >= mb) {
      double value = this / mb;
      return '${value.toStringAsFixed(1)} MB';
    } else if (this >= kb) {
      double value = this / kb;
      return '${value.toStringAsFixed(1)} KB';
    } else {
      // Formats as an integer string if it's a whole number,
      // otherwise keeps it as a regular double string for the raw bytes.
      return '${toInt()} b';
    }
  }
}

extension DoubleRounder on double {
  double get to1dp => (this * 10).round() / 10;
}

extension YesNoChecker on String? {
  bool get isYesOrNo => isYes || isNo;

  bool get isYes =>
      this != null &&
      (this!.toLowerCase().trim() == 'yes' ||
          this!.toLowerCase().trim() == 'y');

  bool get isNo =>
      this != null &&
      (this!.toLowerCase().trim() == 'no' || this!.toLowerCase().trim() == 'n');
}

extension DateTimeFormatter on DateTime {
  String formatDate({bool showTime = false}) {
    // Get the day with ordinal suffix (1st, 2nd, 3rd, etc.)
    String getDayWithSuffix(int day) {
      if (day >= 11 && day <= 13) return '${day}th';
      switch (day % 10) {
        case 1:
          return '${day}st';
        case 2:
          return '${day}nd';
        case 3:
          return '${day}rd';
        default:
          return '${day}th';
      }
    }

    // Map of month numbers to names
    const List<String> months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    final String dayWithSuffix = getDayWithSuffix(day);
    final String month = months[this.month - 1];
    final String year = this.year.toString();

    // Format: "1st October, 2024 | 12:00 AM"
    return '$dayWithSuffix $month, $year${showTime ? ' | ${formatTimeOfDay()}' : ''}';
  }

  String formatTimeOfDay({bool showMinute = true}) {
    final hour = this.hour == 0 ? 12 : this.hour; // Handle 12-hour format
    final minute = this.minute.toString().padLeft(
      2,
      '0',
    ); // Ensure two-digit minutes
    final period = (this.hour < 12) ? 'AM' : 'PM';

    return showMinute ? '$hour:$minute $period' : '$hour $period';
  }
}
