import 'dart:js_interop';
import 'dart:js_interop_unsafe';

// cloud_firestore_web convierte el handler de `runTransaction` en una
// Promise de JS: cualquier excepción lanzada adentro llega como un `Error`
// de JS ("Dart exception thrown from converted Future") con la excepción
// original como JSBoxedDartObject en su propiedad `error`.
Object unboxError(Object error) {
  try {
    final boxed = (error as JSObject).getProperty<JSAny?>('error'.toJS);
    if (boxed != null) return (boxed as JSBoxedDartObject).toDart;
  } catch (_) {}
  return error;
}
