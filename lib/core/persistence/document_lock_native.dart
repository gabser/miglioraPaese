// In-process equivalent for exercising independent stores in tests.
Future<void> _tail = Future.value();
Future<T> withDocumentLock<T>(Future<T> Function() action) {
  final result = _tail.then((_) => action());
  _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
  return result;
}
