import 'dart:js_interop';
import 'dart:js_interop_unsafe';

// cloud_firestore_web convierte el handler de `runTransaction` en una
// Promise de JS: cualquier excepción lanzada adentro llega como un objeto
// JS genérico ("Dart exception thrown from converted Future") con la
// excepción original en su propiedad `error`.
Object unboxError(Object error) {
  try {
    final inner = (error as JSObject).getProperty<JSAny?>('error'.toJS);
    if (inner != null) return inner as Object;
  } catch (_) {}
  return error;
}
