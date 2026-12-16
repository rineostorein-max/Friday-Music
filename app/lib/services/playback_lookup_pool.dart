import 'dart:async';

/// Joins concurrent lookups of the same stream (e.g. a warmup and a Next tap).
/// A retry that excludes a broken URL supersedes an older lookup, so only the
/// still-current result may update the selected-stream cache.
class PlaybackLookupPool<K, V> {
  final _pending = <K, ({Object? retryFor, Future<V> result})>{};

  Future<V> resolve(
    K key, {
    Object? retryFor,
    required Future<V> Function() load,
    required void Function(V) onCurrentResult,
  }) {
    final previous = _pending[key];
    if (previous != null &&
        (retryFor == null || previous.retryFor == retryFor)) {
      return previous.result;
    }

    final completion = Completer<V>();
    final entry = (retryFor: retryFor, result: completion.future);
    _pending[key] = entry;
    unawaited(() async {
      try {
        final result = await load();
        if (identical(_pending[key]?.result, entry.result)) {
          onCurrentResult(result);
        }
        completion.complete(result);
      } catch (error, stack) {
        completion.completeError(error, stack);
      } finally {
        if (identical(_pending[key]?.result, entry.result)) {
          _pending.remove(key);
        }
      }
    }());
    return completion.future;
  }

  void clear() => _pending.clear();
}
