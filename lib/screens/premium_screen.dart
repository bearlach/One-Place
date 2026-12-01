import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/oneplace_session.dart';
import '../services/payment_service.dart';
import '../services/room_feature_catalog.dart';
import '../services/room_feature_service.dart';
import '../services/snap_pay.dart';
import '../theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';

import 'premium_page.dart';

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

class PremiumScreen extends StatefulWidget {
  const PremiumScreen({
    super.key,
    required this.roomId,
    required this.roomName,
    this.isParent = false,
  });

  final dynamic roomId;
  final String roomName;
  final bool isParent;

  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  static Color get brown => AppColors.brown;
  static Color get teal => AppColors.teal;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;
  static Color get gold => AppColors.accent;

  int _step = 0;
  List<PremiumPlan> _plans = [];
  PremiumPlan? _selectedPlan;
  bool _isLoadingPlans = true;
  String? _planError;
  bool _isActivating = false;
  bool _isCheckingStatus = false;
  String? _paymentStatus;
  String? _pendingOrderId;
  bool _isCancelling = false;
  bool _isPremiumActive = false;
  String? _currentPlanCode;
  DateTime? _currentPremiumUntil;

  @override
  void initState() {
    super.initState();
    _loadPlans();
    _muatPendingOrderId();
    _loadCurrentPremium();
  }

  Future<void> _loadCurrentPremium() async {
    try {
      final row = await Supabase.instance.client
          .from('family_room')
          .select('is_premium, premium_expires_at, plan_code, max_members')
          .eq('id_room', widget.roomId)
          .maybeSingle()
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;

      final map = row == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(row as Map);
      final aktif = OnePlaceSession.premiumAktifFromRow(map);
      final planCode = map['plan_code']?.toString().trim().toLowerCase();

      RoomFeatureService.setFallback(
        widget.roomId,
        aktif
            ? RoomFeatureCatalog.featureKeysForPlan(planCode)
            : const <String>[],
      );

      setState(() {
        _isPremiumActive = aktif;
        _currentPlanCode = aktif && planCode != null && planCode.isNotEmpty
            ? planCode
            : null;
        _currentPremiumUntil = aktif
            ? OnePlaceSession.premiumExpiresAtFromRow(map)
            : null;
      });

      // Kalau room sudah Plus, arahkan pilihan ke Family (upgrade), bukan
      // memilih paket yang sama dan ditolak.
      if (_currentPlanCode == 'plus') {
        for (final plan in _plans) {
          if (plan.code.toLowerCase() == 'family') {
            setState(() => _selectedPlan = plan);
            break;
          }
        }
      }
    } catch (e) {
      debugPrint('Gagal memuat paket aktif room: $e');
    }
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

  Future<void> _muatPendingOrderId() async {
    final orderId = await ambilOrderIdPendingTransaksi(widget.roomId);
    if (!mounted) return;
    setState(() => _pendingOrderId = orderId);
  }

  String _formatRupiah(int amount) {
    return NumberFormat.currency(
      locale: context.locale.languageCode,
      name: 'Rp',
      decimalDigits: 0,
    ).format(amount);
  }

  void _tampilkanSnackBar(String pesan) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(pesan, style: GoogleFonts.kanit(fontSize: 11))),
    );
  }

  Future<void> _tampilkanPembayaranBerhasil() async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: gold, shape: BoxShape.circle),
              child: const Icon(
                Icons.check_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'premium.payment_success'.tr(),
              style: GoogleFonts.kanit(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'premium.payment_success_body'.tr(),
              textAlign: TextAlign.center,
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext),
              style: ElevatedButton.styleFrom(
                backgroundColor: brown,
                foregroundColor: Colors.white,
              ),
              child: Text(
                'premium.done'.tr(),
                style: GoogleFonts.kanit(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );

    if (mounted) Navigator.pop(context, true);
  }

  void _nextStep() {
    if (_selectedPlan == null) {
      _tampilkanSnackBar('premium.select_plan_first'.tr());
      return;
    }
    setState(() => _step = 1);
  }

  void _prevStep() {
    if (_step > 0) {
      setState(() => _step -= 1);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _activatePremium() async {
    final plan = _selectedPlan;
    if (plan == null) {
      _tampilkanSnackBar('premium.select_plan_first'.tr());
      return;
    }

    if (_isPremiumActive) {
      final current = _currentPlanCode?.toLowerCase();
      final target = plan.code.toLowerCase();
      if (current == target) {
        _tampilkanSnackBar('premium.same_plan_active'.tr());
        return;
      }
      if (current == 'family' && target == 'plus') {
        _tampilkanSnackBar('premium.cannot_downgrade'.tr());
        return;
      }
    }

    setState(() {
      _isActivating = true;
      _paymentStatus = null;
    });

    try {
      final transaksi = await buatTransaksi(
        roomId: widget.roomId,
        planCode: plan.code,
      );
      if (!mounted) return;

      if (transaksi == null) {
        _tampilkanSnackBar('premium.payment_create_failed'.tr());
        return;
      }

      final redirectUrl = transaksi.redirectUrl;
      final uri = Uri.tryParse(redirectUrl);
      if (uri == null || !uri.hasScheme) {
        _tampilkanSnackBar('premium.payment_link_invalid'.tr());
        return;
      }

      await _muatPendingOrderId();
      if (!mounted) return;

      // Web tidak mendukung WebView. Pakai popup Snap.js resmi Midtrans
      // (punya callback & menutup sendiri setelah bayar). JANGAN memakai
      // iframe redirect karena Finish Redirect Midtrans (example.com) akan
      // ikut tampil dan user tidak kembali ke aplikasi.
      if (kIsWeb) {
        final token = transaksi.snapToken;
        if (token == null || token.isEmpty) {
          _tampilkanSnackBar('premium.payment_create_failed'.tr());
          return;
        }

        await SnapPay.pay(token: token);
        if (!mounted) return;

        // Setelah popup tutup, cek status sebentar. Kalau user membayar di
        // tab/simulator lain, tombol "Cek status pembayaran" di bawah bisa
        // dipakai untuk mengecek ulang kapan saja.
        await _muatPendingOrderId();
        await _checkPaymentStatus();
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => PaymentWebViewPage(
            redirectUrl: redirectUrl,
            onPaymentFinished: _checkPaymentStatus,
          ),
        ),
      );
      if (!mounted) return;
      await _muatPendingOrderId();
    } on BuatTransaksiException catch (e) {
      _tampilkanSnackBar(_pesanBuatTransaksi(e));
    } catch (e) {
      debugPrint('Error alur pembayaran premium: $e');
      _tampilkanSnackBar('premium.payment_prepare_failed'.tr());
    } finally {
      if (mounted) setState(() => _isActivating = false);
    }
  }

  Future<void> _checkPaymentStatus() async {
    if (!mounted) return;

    setState(() {
      _isActivating = false;
      _isCheckingStatus = true;
      _paymentStatus = null;
    });

    var aktif = false;
    try {
      // Cari transaksi pending dulu: kalau user upgrade Plus -> Family, kita
      // harus menunggu paket Family aktif, bukan sekadar "room sudah premium".
      String? targetPlan;
      try {
        final pending = await ambilTransaksiPendingTerakhir(widget.roomId)
            .timeout(const Duration(seconds: 6));
        targetPlan = pending?['plan_code']?.toString().trim().toLowerCase();
      } catch (e) {
        debugPrint('Gagal membaca transaksi pending: $e');
      }

      // Pastikan server memeriksa transaksi pending ke Midtrans dan langsung
      // mengaktifkan paket + fiturnya (tidak hanya menunggu webhook).
      await sinkronkanPembayaranPremium(
        roomId: widget.roomId.toString(),
      ).timeout(const Duration(seconds: 15), onTimeout: () => false);

      void onPending(int attempt) {
        if (!mounted) return;
        setState(() => _paymentStatus = 'Menunggu konfirmasi pembayaran');
        if (attempt == 0) {
          _tampilkanSnackBar('premium.waiting_confirmation'.tr());
        }
      }

      if (targetPlan != null && targetPlan.isNotEmpty) {
        aktif = await tungguPaketPremiumAktif(
          widget.roomId,
          targetPlan,
          attempts: 5,
          delay: const Duration(seconds: 1),
          onPending: onPending,
        ).timeout(
          const Duration(seconds: 20),
          onTimeout: () => false,
        );
      } else {
        aktif = await tungguRuangPremiumAktif(
          widget.roomId,
          attempts: 4,
          delay: const Duration(seconds: 1),
          onPending: onPending,
        ).timeout(
          const Duration(seconds: 20),
          onTimeout: () => false,
        );
      }
    } catch (e) {
      debugPrint('Gagal cek status pembayaran: $e');
      aktif = false;
    }

    if (!mounted) return;

    if (aktif) {
      // Jangan sampai spinner macet kalau refresh fitur lambat/gagal.
      try {
        await RoomFeatureService.refreshAfterPayment(
          widget.roomId,
        ).timeout(const Duration(seconds: 8), onTimeout: () => <String>{});
      } catch (e) {
        debugPrint('Gagal refresh fitur setelah bayar: $e');
      }
      if (!mounted) return;
      setState(() {
        _isCheckingStatus = false;
        _paymentStatus = 'Pembayaran berhasil';
      });
      // Perbarui banner/badge paket aktif (Plus/Family) di layar ini.
      await _loadCurrentPremium();
      if (!mounted) return;
      await _tampilkanPembayaranBerhasil();
      return;
    }

    if (!mounted) return;
    setState(() {
      _isCheckingStatus = false;
      _paymentStatus = 'Menunggu konfirmasi pembayaran';
    });
    _tampilkanSnackBar('premium.status_not_confirmed'.tr());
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
          style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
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
        _tampilkanSnackBar('premium.cancel_failed'.tr());
        return;
      }

      setState(() {
        _pendingOrderId = null;
        _isCheckingStatus = false;
        _paymentStatus = null;
        _step = 0;
      });
      _tampilkanSnackBar('premium.order_cancelled'.tr());
    } on BatalTransaksiException catch (e) {
      if (!mounted) return;
      if (e.alasan == AlasanGagalBatalTransaksi.sudahTidakPending) {
        await _muatPendingOrderId();
        await _checkPaymentStatus();
        return;
      }
      _tampilkanSnackBar(_pesanBatalTransaksi(e));
    } catch (e) {
      debugPrint('Error membatalkan pesanan premium: $e');
      _tampilkanSnackBar('premium.cancel_failed'.tr());
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  // ============================================================
  // STEP 0 -- Pilih paket
  // ============================================================
  Widget _buildStepPlan() {
    if (_isLoadingPlans) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    if (_planError != null) {
      return Center(
        child: Text(
          _planError!,
          textAlign: TextAlign.center,
          style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54),
        ),
      );
    }

    if (_plans.isEmpty) {
      return Center(
        child: Text(
          'premium.no_active_plans'.tr(),
          textAlign: TextAlign.center,
          style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54),
        ),
      );
    }

    var activePlanLabel = _currentPlanCode ?? '-';
    for (final plan in _plans) {
      if (plan.code.toLowerCase() == (_currentPlanCode ?? '')) {
        activePlanLabel = plan.nama;
        break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'premium.choose_plan'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'premium.plan_description'.tr(),
          style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
        ),
        if (_isPremiumActive) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.workspace_premium_rounded,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'premium.active_plan_banner'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 10,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          activePlanLabel,
                          if (_currentPremiumUntil != null)
                            'premium.active_plan_until'.tr(
                              namedArgs: {
                                'date': DateFormat.yMMMd(
                                  context.locale.languageCode,
                                ).format(_currentPremiumUntil!.toLocal()),
                              },
                            ),
                        ].join(' • '),
                        style: GoogleFonts.kanit(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.brown,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        ..._plans.map((plan) {
          final isSelected = _selectedPlan?.code == plan.code;
          final highlightFamily = plan.highlightsFamily;
          final isCurrent =
              _isPremiumActive &&
              _currentPlanCode == plan.code.toLowerCase();

          return GestureDetector(
            onTap: () => setState(() => _selectedPlan = plan),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isSelected ? cream : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: highlightFamily
                      ? AppColors.accent
                      : isSelected
                      ? brown
                      : Colors.grey.shade200,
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
                        color: isSelected ? brown : Colors.grey.shade400,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              plan.nama,
                              style: GoogleFonts.kanit(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'premium.max_members'.tr(
                                namedArgs: {'max': '${plan.maxMembers}'},
                              ),
                              style: GoogleFonts.kanit(
                                fontSize: 10,
                                color: Colors.black45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isCurrent)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.brown,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'premium.active_badge'.tr(),
                            style: GoogleFonts.kanit(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      Text(
                        _formatRupiah(plan.price),
                        style: GoogleFonts.kanit(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: brown,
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
                                  ? brown
                                  : Colors.black54,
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
        const SizedBox(height: 4),
        Text(
          'premium.price_note'.tr(),
          style: GoogleFonts.kanit(fontSize: 9.5, color: Colors.black38),
        ),
      ],
    );
  }

  Widget _buildStepSummary() {
    final plan = _selectedPlan;

    Widget row(String label, String value, {bool bold = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: GoogleFonts.kanit(fontSize: 11.5, color: Colors.black54),
            ),
            Text(
              value,
              style: GoogleFonts.kanit(
                fontSize: 12,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: bold ? brown : Colors.black87,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'premium.summary'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              row('premium.room_label'.tr(), widget.roomName),
              row('premium.plan_label'.tr(), plan?.nama ?? '-'),
              row(
                'premium.member_limit_label'.tr(),
                plan == null
                    ? '-'
                    : 'premium.max_members'.tr(
                        namedArgs: {'max': '${plan.maxMembers}'},
                      ),
              ),
              row(
                'premium.duration_label'.tr(),
                plan == null
                    ? '-'
                    : 'premium.months'.tr(
                        namedArgs: {'count': '${plan.durationMonths}'},
                      ),
              ),
              const Divider(height: 20),
              row(
                'premium.price_label'.tr(),
                plan == null ? '-' : _formatRupiah(plan.price),
                bold: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cream,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 18, color: brown),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'premium.payment_method_hint'.tr(),
                  style: GoogleFonts.kanit(fontSize: 11, color: Colors.black87),
                ),
              ),
            ],
          ),
        ),
        if (_isCheckingStatus)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Text(
                  'premium.checking_status_db'.tr(),
                  style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
          ),
        if (_paymentStatus != null && !_isCheckingStatus)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cream,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  statusPembayaranIcon(_paymentStatus),
                  color: statusPembayaranWarna(_paymentStatus),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'premium.latest_transaction_status'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 10,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _statusLabelKey(_paymentStatus).tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: statusPembayaranWarna(_paymentStatus),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (_pendingOrderId != null || _paymentStatus != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton.icon(
                onPressed: _isCheckingStatus ? null : _checkPaymentStatus,
                icon: _isCheckingStatus
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  'premium.check_status'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: brown,
                  side: BorderSide(color: brown.withValues(alpha: 0.4)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton(
            onPressed: _isActivating || _selectedPlan == null
                ? null
                : _activatePremium,
            style: ElevatedButton.styleFrom(
              backgroundColor: gold,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isActivating
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'premium.pay_and_activate'.tr(),
                    style: GoogleFonts.kanit(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildStepDots() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(2, (index) {
        final isActive = index <= _step;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: index == _step ? 22 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: isActive ? gold : Colors.grey.shade300,
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isParent) {
      return Scaffold(
        backgroundColor: offWhite,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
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
                          color: brown,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: gold,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.workspace_premium_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'premium.room_full'.tr(
                    namedArgs: {'roomName': widget.roomName},
                  ),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.kanit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cream,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 18, color: brown),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'premium.parents_only'.tr(),
                          style: GoogleFonts.kanit(
                            fontSize: 11,
                            color: Colors.black87,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: Column(
          children: [
            // HEADER
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              decoration: BoxDecoration(
                color: cream,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(26),
                  bottomRight: Radius.circular(26),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: _prevStep,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.chevron_left_rounded,
                            size: 20,
                            color: brown,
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
                  const SizedBox(height: 14),
                  _buildStepDots(),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _step == 0 ? _buildStepPlan() : _buildStepSummary(),
              ),
            ),

            if (_pendingOrderId != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: _isCancelling || _isActivating
                        ? null
                        : _konfirmasiBatalkanPesanan,
                    icon: _isCancelling
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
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
              ),

            if (_step == 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: _nextStep,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: brown,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'premium.continue'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
