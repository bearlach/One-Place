import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/oneplace_session.dart';
import '../services/payment_service.dart';
import '../services/room_feature_service.dart';
import '../theme/app_theme.dart';

String _statusLabelKey(String? status) {
  switch (status) {
    case 'Pembayaran berhasil':
      return 'premium.payment_success';
    case 'Menunggu konfirmasi pembayaran':
      return 'premium.waiting_confirmation';
    case 'Menunggu pembayaran':
      return 'premium.status_waiting_payment';
    case 'Pembayaran gagal':
      return 'premium.status_payment_failed';
    default:
      return 'premium.status_unknown';
  }
}

String _pesanBuatTransaksi(BuatTransaksiException e) {
  switch (e.alasan) {
    case AlasanGagalTransaksi.bukanAdmin:
      return 'premium.only_admin'.tr();
    case AlasanGagalTransaksi.sudahPremium:
      return 'premium.already_premium'.tr();
    case AlasanGagalTransaksi.lain:
      return 'premium.payment_create_failed'.tr();
  }
}

String _pesanBatalTransaksi(BatalTransaksiException e) {
  switch (e.alasan) {
    case AlasanGagalBatalTransaksi.tidakDitemukan:
      return 'premium.order_not_found'.tr();
    case AlasanGagalBatalTransaksi.sudahTidakPending:
      return 'premium.order_no_longer_pending'.tr();
    case AlasanGagalBatalTransaksi.midtransDitolak:
      return 'premium.cancel_rejected'.tr();
    case AlasanGagalBatalTransaksi.lain:
      return 'premium.cancel_failed'.tr();
  }
}

class PremiumPage extends StatefulWidget {
  const PremiumPage({super.key, this.roomId});

  final dynamic roomId;

  @override
  State<PremiumPage> createState() => _PremiumPageState();
}

class _PremiumPageState extends State<PremiumPage> {
  bool _isProcessing = false;
  bool _isCheckingStatus = false;
  String? _status;
  List<PremiumPlan> _plans = [];
  PremiumPlan? _selectedPlan;
  bool _isLoadingPlans = true;
  String? _planError;
  dynamic _resolvedRoomId;
  String? _pendingOrderId;
  bool _isCancelling = false;

  @override
  void initState() {
    super.initState();
    _loadPlans();
    _muatPendingOrderId();
  }

  Future<void> _loadPlans() async {
    try {
      final plans = await ambilPaketPremiumAktif();
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _selectedPlan = plans.isEmpty ? null : plans.first;
        _isLoadingPlans = false;
      });
    } catch (e) {
      debugPrint('Gagal memuat paket premium: $e');
      if (!mounted) return;
      setState(() {
        _isLoadingPlans = false;
        _planError = 'premium.load_failed'.tr();
      });
    }
  }

  Future<dynamic> _resolveRoomId() async {
    if (widget.roomId != null) return widget.roomId;
    return OnePlaceSession.findRoomId(OnePlaceSession.currentUserId ?? '');
  }

  Future<void> _muatPendingOrderId() async {
    final roomId = await _resolveRoomId();
    if (roomId == null) return;

    final orderId = await ambilOrderIdPendingTransaksi(roomId);
    if (!mounted) return;
    setState(() {
      _resolvedRoomId = roomId;
      _pendingOrderId = orderId;
    });
  }

  String _formatRupiah(int amount) {
    return NumberFormat.currency(
      locale: context.locale.languageCode,
      name: 'Rp',
      decimalDigits: 0,
    ).format(amount);
  }

  Future<void> _upgradePremium() async {
    final plan = _selectedPlan;
    if (plan == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('premium.select_plan_first'.tr())));
      return;
    }

    setState(() {
      _isProcessing = true;
      _status = null;
    });

    final roomId = await _resolveRoomId();
    if (!mounted) return;

    if (roomId == null) {
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('premium.room_not_found'.tr())));
      return;
    }

    try {
      final transaksi = await buatTransaksi(
        roomId: roomId,
        planCode: plan.code,
      );
      if (!mounted) return;

      if (transaksi == null) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('premium.payment_create_failed'.tr())),
        );
        return;
      }

      final redirectUrl = transaksi.redirectUrl;
      final uri = Uri.tryParse(redirectUrl);
      if (uri == null || !uri.hasScheme) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('premium.payment_link_invalid'.tr())),
        );
        return;
      }

      await _muatPendingOrderId();
      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => PaymentWebViewPage(
            redirectUrl: redirectUrl,
            onPaymentFinished: () => _checkPaymentStatus(roomId),
          ),
        ),
      );

      if (!mounted) return;
      await _muatPendingOrderId();
      if (!mounted) return;
      setState(() => _isProcessing = false);
    } on BuatTransaksiException catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_pesanBuatTransaksi(e))));
    } catch (e) {
      debugPrint('Error alur pembayaran premium: $e');
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('premium.payment_prepare_failed'.tr())),
      );
    }
  }

  Future<void> _checkPaymentStatus(dynamic roomId) async {
    if (!mounted) return;

    setState(() {
      _isProcessing = false;
      _isCheckingStatus = true;
      _status = null;
    });

    final aktif = await tungguRuangPremiumAktif(
      roomId,
      onPending: (attempt) {
        if (!mounted) return;
        setState(() => _status = 'Menunggu konfirmasi pembayaran');
        if (attempt == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('premium.waiting_confirmation'.tr())),
          );
        }
      },
    );

    if (!mounted) return;
    if (aktif) await RoomFeatureService.refreshAfterPayment(roomId);
    setState(() {
      _isCheckingStatus = false;
      _status = aktif
          ? 'Pembayaran berhasil'
          : 'Menunggu konfirmasi pembayaran';
    });
  }

  Future<void> _konfirmasiBatalkanPesanan() async {
    final orderId = _pendingOrderId;
    if (orderId == null || orderId.isEmpty) return;

    final sudahDikonfirmasi = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'premium.cancel_order_title'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'premium.cancel_order_body'.tr(),
          style: GoogleFonts.kanit(
            fontSize: 11,
            color: AppColors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'back'.tr(),
              style: GoogleFonts.kanit(fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            child: Text(
              'premium.cancel_order'.tr(),
              style: GoogleFonts.kanit(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (sudahDikonfirmasi != true || !mounted) return;
    await _batalkanPesanan(orderId);
  }

  Future<void> _batalkanPesanan(String orderId) async {
    setState(() => _isCancelling = true);

    try {
      final berhasil = await batalkanTransaksi(orderId);
      if (!mounted) return;

      if (!berhasil) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('premium.cancel_failed'.tr())));
        return;
      }

      setState(() {
        _pendingOrderId = null;
        _isCheckingStatus = false;
        _status = null;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('premium.order_cancelled'.tr())));
    } on BatalTransaksiException catch (e) {
      if (!mounted) return;
      if (e.alasan == AlasanGagalBatalTransaksi.sudahTidakPending) {
        await _muatPendingOrderId();
        await _checkPaymentStatus(_resolvedRoomId);
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_pesanBatalTransaksi(e))));
    } catch (e) {
      debugPrint('Error membatalkan pesanan premium: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('premium.cancel_failed'.tr())));
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  Widget _buildPlanList() {
    if (_isLoadingPlans) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    if (_planError != null || _plans.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          _planError ?? 'premium.no_active_plans'.tr(),
          textAlign: TextAlign.center,
          style: GoogleFonts.kanit(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'premium.choose_plan'.tr(),
          style: GoogleFonts.kanit(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        ..._plans.map((plan) {
          final isSelected = _selectedPlan?.code == plan.code;
          final highlightFamily = plan.highlightsFamily;

          return GestureDetector(
            onTap: () => setState(() => _selectedPlan = plan),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.cream : AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: highlightFamily
                      ? AppColors.accent
                      : isSelected
                      ? AppColors.brown
                      : AppColors.divider,
                  width: highlightFamily || isSelected ? 1.5 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isSelected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: isSelected
                            ? AppColors.brown
                            : Colors.grey.shade400,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              plan.nama,
                              style: GoogleFonts.kanit(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'premium.max_members'.tr(
                                namedArgs: {'max': '${plan.maxMembers}'},
                              ),
                              style: GoogleFonts.kanit(
                                fontSize: 10,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        _formatRupiah(plan.price),
                        style: GoogleFonts.kanit(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brown,
                        ),
                      ),
                    ],
                  ),
                  if (highlightFamily) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'premium.family_highlight'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brown,
                        ),
                      ),
                    ),
                  ],
                  if (plan.fitur.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: plan.fitur.map((feature) {
                        final isFamilyFeature = plan.isFamilyDiffFeature(
                          feature,
                        );
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isFamilyFeature
                                ? Colors.amber.shade50
                                : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(8),
                            border: isFamilyFeature
                                ? Border.all(
                                    color: AppColors.accent.withValues(
                                      alpha: 0.45,
                                    ),
                                  )
                                : null,
                          ),
                          child: Text(
                            plan.displayFeature(feature),
                            style: GoogleFonts.kanit(
                              fontSize: 9,
                              fontWeight: isFamilyFeature
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: isFamilyFeature
                                  ? AppColors.brown
                                  : AppColors.textSecondary,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(26),
                  bottomRight: Radius.circular(26),
                ),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.chevron_left_rounded,
                        size: 20,
                        color: AppColors.brown,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        'premium.upgrade'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 32),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.workspace_premium_rounded,
                        color: Colors.white,
                        size: 34,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'premium.enjoy_all_features'.tr(),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.kanit(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'premium.intro_description'.tr(),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        height: 1.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _buildPlanList(),
                    if (_pendingOrderId != null) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 42,
                        child: OutlinedButton.icon(
                          onPressed: _isProcessing || _isCancelling
                              ? null
                              : _konfirmasiBatalkanPesanan,
                          icon: _isCancelling
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  Icons.cancel_outlined,
                                  size: 16,
                                  color: Colors.red.shade700,
                                ),
                          label: Text(
                            _isCancelling
                                ? 'premium.cancelling'.tr()
                                : 'premium.cancel_order'.tr(),
                            style: GoogleFonts.kanit(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red.shade700,
                            side: BorderSide(color: Colors.red.shade200),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        onPressed: _isProcessing || _selectedPlan == null
                            ? null
                            : _upgradePremium,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brown,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _isProcessing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'premium.upgrade'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    if (_isCheckingStatus) ...[
                      const SizedBox(height: 20),
                      const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'premium.checking_payment_status'.tr(),
                        textAlign: TextAlign.center,
                        style: GoogleFonts.kanit(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (_status != null && !_isCheckingStatus) ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              statusPembayaranIcon(_status),
                              color: statusPembayaranWarna(_status),
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'premium.latest_transaction_status'.tr(),
                                    style: GoogleFonts.kanit(
                                      fontSize: 11,
                                      color: AppColors.textHint,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _statusLabelKey(_status).tr(),
                                    style: GoogleFonts.kanit(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: statusPembayaranWarna(_status),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PaymentWebViewPage extends StatefulWidget {
  const PaymentWebViewPage({
    super.key,
    required this.redirectUrl,
    this.onPaymentFinished,
  });

  final String redirectUrl;
  final VoidCallback? onPaymentFinished;

  @override
  State<PaymentWebViewPage> createState() => _PaymentWebViewPageState();
}

class _PaymentWebViewPageState extends State<PaymentWebViewPage> {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _hasFinished = false;

  void _closeAndCheckStatus() {
    if (_hasFinished) return;
    _hasFinished = true;

    final onPaymentFinished = widget.onPaymentFinished;
    Navigator.of(context).pop();
    onPaymentFinished?.call();
  }

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (request.url.startsWith('http://example.com') ||
                request.url.startsWith('https://example.com')) {
              _closeAndCheckStatus();
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
        ),
      );

    final uri = Uri.tryParse(widget.redirectUrl);
    if (uri != null) {
      _controller.loadRequest(uri);
    } else {
      _isLoading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _closeAndCheckStatus();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.brown,
          foregroundColor: Colors.white,
          title: Text(
            'premium.payment_title'.tr(),
            style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          automaticallyImplyLeading: false,
          actions: [
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: _closeAndCheckStatus,
            ),
          ],
        ),
        body: Stack(
          children: [
            WebViewWidget(controller: _controller),
            if (_isLoading)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: LinearProgressIndicator(minHeight: 2),
              ),
          ],
        ),
      ),
    );
  }
}
