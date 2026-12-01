import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

const String _snapScriptUrl =
    'https://app.sandbox.midtrans.com/snap/snap.js';
const String _clientKey = 'Mid-client-VK7icTPHbmtaR0pR';

@JS('snap')
external JSObject? get _snapGlobal;

extension type _SnapAPI(JSObject _) implements JSObject {
  external void pay(JSString token, JSObject options);
  external void hide();
}

/// Popup pembayaran resmi Midtrans (Snap.js) untuk Flutter Web.
///
/// Memakai callback onSuccess/onPending/onError/onClose sehingga setelah
/// pembayaran selesai popup menutup sendiri dan kembali ke aplikasi
/// (tidak lagi menampilkan halaman finish seperti example.com).
class SnapPay {
  static bool _loaded = false;
  static Future<void>? _loading;

  static Future<void> _ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _loadScript();
  }

  static Future<void> _loadScript() async {
    final completer = Completer<void>();
    final script = web.HTMLScriptElement()
      ..src = _snapScriptUrl
      ..setAttribute('data-client-key', _clientKey);

    script.onload = ((web.Event _) {
      _loaded = true;
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    script.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Gagal memuat Snap.js'));
      }
    }).toJS;

    (web.document.head ?? web.document.body)!.append(script);
    try {
      await completer.future.timeout(const Duration(seconds: 15));
    } catch (_) {
      // Biarkan percobaan berikutnya memuat ulang script.
      _loading = null;
      rethrow;
    }
  }

  static Future<void> pay({required String token}) async {
    await _ensureLoaded();
    final snap = _snapGlobal;
    if (snap == null) {
      throw StateError('Snap.js tidak tersedia');
    }

    final completer = Completer<void>();
    void finish() {
      if (!completer.isCompleted) completer.complete();
    }

    final options = JSObject();
    options.setProperty('onSuccess'.toJS, ((JSAny? _) => finish()).toJS);
    options.setProperty('onError'.toJS, ((JSAny? _) => finish()).toJS);
    options.setProperty('onClose'.toJS, (() => finish()).toJS);

    _SnapAPI(snap).pay(token.toJS, options);
    try {
      // Jangan menggantung selamanya kalau popup tidak pernah memicu
      // callback (mis. diblokir browser atau ditutup paksa).
      await completer.future.timeout(const Duration(minutes: 3));
    } on TimeoutException {
      try {
        _SnapAPI(snap).hide();
      } catch (_) {}
    }
  }
}
