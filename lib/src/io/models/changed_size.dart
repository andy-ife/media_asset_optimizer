import 'dart:convert';

class ChangedSize {
  final int before;
  final int after;

  const ChangedSize({required this.before, required this.after});

  String toJson() {
    return jsonEncode({'before': before, 'after': after});
  }

  factory ChangedSize.fromJson(String json) {
    final jsonMap = jsonDecode(json);
    return ChangedSize(before: jsonMap['before'], after: jsonMap['after']);
  }
}
