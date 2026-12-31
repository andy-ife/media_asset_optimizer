/// Represents before-and-after values of an object [T] that changed.
///
/// In practice, we use this to hold the size and hash values of an asset before and after compression -
/// `ChangedValue<int>` and `ChangedValue<String>` respectively.
class ChangedValue<T extends Comparable> {
  final T before;
  final T? after;

  /// Create a [ChangedValue] with former value [before] and current value [after].
  const ChangedValue({required this.before, required this.after});

  Map<String, dynamic> toJson() {
    return {'before': before, 'after': after};
  }

  factory ChangedValue.fromJson(Map<String, dynamic> json) {
    return ChangedValue(before: json['before'], after: json['after']);
  }

  @override
  String toString() => 'ChangedValue(before: $before, after: $after)';

  ChangedValue<T> copyWith({T? before, T? Function()? after}) {
    return ChangedValue(
      before: before ?? this.before,
      after: after == null ? this.after : after(),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ChangedValue && before == other.before && after == other.after;
  }

  @override
  int get hashCode => Object.hash(before, after);
}
