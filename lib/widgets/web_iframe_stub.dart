import 'package:flutter/widgets.dart';

/// Stub untuk platform selain web. Tidak pernah ditampilkan karena alur
/// pembayaran di mobile memakai WebView.
class WebIframe extends StatelessWidget {
  const WebIframe({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
