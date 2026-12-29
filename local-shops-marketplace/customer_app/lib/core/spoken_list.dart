/// Turns speech into lines: a pause works like a comma.
///
/// Speech engines repeat the whole sentence with every new word, so this
/// remembers after which word each pause came.
class SpokenList {
  final List<String> _finished = [];
  final List<int> _pauses = [];
  List<String> _words = const [];

  /// Everything heard since listening last started.
  void hear(String transcript) {
    _words = transcript.trim().split(RegExp(r'\s+'))
      ..removeWhere((word) => word.isEmpty);
  }

  void pause() {
    if (_words.isNotEmpty && !_pauses.contains(_words.length)) {
      _pauses.add(_words.length);
    }
  }

  /// The engine stopped; what it hears next starts from nothing.
  void endSession() {
    _finished.addAll(_current);
    _pauses.clear();
    _words = const [];
  }

  List<String> get _current {
    final lines = <String>[];
    var start = 0;
    // The engine may correct earlier words and shorten the sentence.
    for (final end in [
      ..._pauses.where((pause) => pause < _words.length),
      _words.length,
    ]) {
      if (end > start) lines.add(_words.sublist(start, end).join(' '));
      if (end > start) start = end;
    }
    return lines;
  }

  List<String> get lines => [..._finished, ..._current];
}
