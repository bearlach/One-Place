// Pemilih implementasi iframe sesuai platform.
// Di web memakai iframe sungguhan; di mobile/desktop memakai stub kosong
// (mobile tetap memakai WebView lewat PaymentWebViewPage).
export 'web_iframe_stub.dart'
    if (dart.library.js_interop) 'web_iframe_web.dart';
