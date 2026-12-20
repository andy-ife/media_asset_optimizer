/// Holds the size of an asset before and after compression
class ChangedSize {
  final int before;
  final int? after;

  const ChangedSize({required this.before, required this.after});

  Map<String, dynamic> toJson() {
    return {'before': before, 'after': after};
  }

  factory ChangedSize.fromJson(Map<String, dynamic> json) {
    return ChangedSize(before: json['before'], after: json['after']);
  }

  @override
  String toString() => 'ChangedSize(before: $before, after: $after)';

  /// Creates a copy with the provided values replacing the current values.
  ChangedSize copyWith({int? before, int? Function()? after}) {
    return ChangedSize(
      before: before ?? this.before,
      after: after == null ? this.after : after(),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChangedSize && before == other.before && after == other.after;
  }

  @override
  int get hashCode => Object.hash(before, after);
}

/// Holds the file hash of an asset before and after compression
class ChangedHash {
  final String before;
  final String? after;

  const ChangedHash({required this.before, required this.after});

  Map<String, dynamic> toJson() {
    return {'before': before, 'after': after};
  }

  factory ChangedHash.fromJson(Map<String, dynamic> json) {
    return ChangedHash(before: json['before'], after: json['after']);
  }

  @override
  String toString() => 'ChangedHash(before: $before, after: $after)';

  /// Creates a copy with the provided values replacing the current values.
  ChangedHash copyWith({String? before, String? Function()? after}) {
    return ChangedHash(
      before: before ?? this.before,
      after: after == null ? this.after : after(),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChangedHash && before == other.before && after == other.after;
  }

  @override
  int get hashCode => Object.hash(before, after);
}
