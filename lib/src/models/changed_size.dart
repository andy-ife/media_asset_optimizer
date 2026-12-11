class ChangedSize {
  final int before;
  final int after;

  const ChangedSize({required this.before, required this.after});

  Map<String, dynamic> toJson() {
    return {'before': before, 'after': after};
  }

  factory ChangedSize.fromJson(Map<String, dynamic> json) {
    return ChangedSize(before: json['before'], after: json['after']);
  }
}
