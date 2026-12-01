import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Iframe sungguhan untuk Flutter Web (mis. halaman pembayaran Midtrans).
///
/// WebView tidak didukung di web, jadi halaman Snap di-embed lewat
/// HtmlElementView + HTMLIFrameElement.
class WebIframe extends StatefulWidget {
  const WebIframe({super.key, required this.url});

  final String url;

  @override
  State<WebIframe> createState() => _WebIframeState();
}

class _WebIframeState extends State<WebIframe> {
  static int _seq = 0;
  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _viewType =
        'onepay-iframe-${_seq++}-${DateTime.now().microsecondsSinceEpoch}';

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (_) {
      final iframe = web.HTMLIFrameElement()
        ..src = widget.url
        ..allow = 'payment'
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.backgroundColor = '#ffffff';
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
