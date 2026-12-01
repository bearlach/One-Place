/// Stub non-web. Pembayaran di mobile/desktop memakai WebView, bukan Snap.js.
class SnapPay {
  static Future<void> pay({required String token}) async {
    throw UnsupportedError('Snap.js hanya tersedia di web.');
  }
}
