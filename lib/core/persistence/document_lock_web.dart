import 'dart:js_interop';

@JS('navigator.locks.request')
external JSPromise<JSAny?> _request(JSString name, JSFunction callback);

/// Return the promise to the browser to keep the lock across every await.
/// The profile is origin-wide, so bootstrap and reset use the same lock.
Future<T> withDocumentLock<T>(Future<T> Function() action) async {
  late T result;
  Object? failure;
  StackTrace? trace;
  Future<JSAny?> execute() async {
    try {
      result = await action();
    } catch (error, stack) {
      failure = error;
      trace = stack;
    }
    return null;
  }

  try {
    await _request(
      'migliorapaese-local-data'.toJS,
      ((JSAny? _) => execute().toJS).toJS,
    ).toDart;
  } catch (_) {
    throw const FormatException('Web Locks non disponibile');
  }
  if (failure != null) Error.throwWithStackTrace(failure!, trace!);
  return result;
}
