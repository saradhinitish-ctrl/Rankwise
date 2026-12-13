/// One chat message as the sync layer sees it. The encrypted local database (drift + SQLCipher) implements [MessageStore].
class Msg {
  const Msg({required this.id, required this.sender, required this.ts, required this.idx, required this.text});
  final String id, sender, text;
  final int ts, idx;

  /// Deterministic order that every device computes identically.
  int compareTo(Msg o) {
    final c = ts.compareTo(o.ts);
    if (c != 0) return c;
    final s = sender.compareTo(o.sender);
    return s != 0 ? s : idx.compareTo(o.idx);
  }

  Map<String, Object> toJson() => {'id': id, 's': sender, 'ts': ts, 'i': idx, 'x': text};
  static Msg fromJson(Map<String, dynamic> j) => Msg(id: j['id'] as String, sender: j['s'] as String, ts: j['ts'] as int, idx: j['i'] as int, text: j['x'] as String);
}

abstract class MessageStore {
  /// Returns false when the id is already present (idempotent by message id, 9.4).
  bool insert(Msg m);
  List<Msg> all();
}

class MemoryStore implements MessageStore {
  final Map<String, Msg> _byId = {};
  @override
  bool insert(Msg m) => _byId.putIfAbsent(m.id, () => m) == m;
  @override
  List<Msg> all() => _byId.values.toList()..sort((a, b) => a.compareTo(b));
}
