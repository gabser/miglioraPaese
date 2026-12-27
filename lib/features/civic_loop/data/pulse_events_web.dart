import 'dart:js_interop';

@JS('window.addEventListener')
external void _add(JSString name, JSFunction callback);
@JS('window.removeEventListener')
external void _remove(JSString name, JSFunction callback);

void Function() watchArchive(void Function() refresh) {
  final callback = ((JSAny? _) => refresh()).toJS;
  const events = ['storage', 'pageshow', 'focus'];
  for (final event in events) {
    _add(event.toJS, callback);
  }
  return () {
    for (final event in events) {
      _remove(event.toJS, callback);
    }
  };
}
