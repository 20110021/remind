/// Runs asynchronous work one piece at a time, in the order it was asked for.
class Turns {
  Future<void>? _last;

  bool get busy => _last != null;

  Future<T> call<T>(Future<T> Function() run) {
    final before = _last;
    final result = before == null ? run() : before.then((_) => run());
    late final Future<void> mine;
    mine = result.then<void>((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_last, mine)) _last = null;
    });
    _last = mine;
    return result;
  }
}
