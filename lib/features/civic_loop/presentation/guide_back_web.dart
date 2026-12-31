import 'dart:js_interop';

@JS('window.history.go')
external void moveInHistory(int delta);
