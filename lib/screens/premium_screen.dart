import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _PremiumPlan {
  final int months;
  final String label;
  final int totalPrice;
  final String? badge;

  const _PremiumPlan({
    required this.months,
    required this.label,
    required this.totalPrice,
    this.badge,
  });

  int get originalPrice => months * _PremiumPlan.basePricePerMonth;
  int get discountPercent =>
      originalPrice == 0 ? 0 : (((originalPrice - totalPrice) / originalPrice) * 100).round();

  static const int basePricePerMonth = 99000;
}

class _PaymentMethod {
  final String id;
  final String label;
  final IconData icon;

  const _PaymentMethod({required this.id, required this.label, required this.icon});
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
  static const Color brown = Color(0xFF694A47);
  static const Color teal = Color(0xFF96C1C5);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);
  static const Color gold = Color(0xFFE3B23C);

  static const List<_PremiumPlan> _plans = [
    _PremiumPlan(months: 1, label: '1 Bulan', totalPrice: 45000),
    _PremiumPlan(months: 3, label: '3 Bulan', totalPrice: 121000, badge: 'Hemat 10%'),
    _PremiumPlan(months: 6, label: '6 Bulan', totalPrice: 216000, badge: 'Hemat 20%'),
    _PremiumPlan(months: 12, label: '12 Bulan', totalPrice: 378000, badge: 'Paling Hemat'),
  ];

  static const List<_PaymentMethod> _paymentMethods = [
    _PaymentMethod(id: 'qris', label: 'QRIS', icon: Icons.qr_code_rounded),
    _PaymentMethod(id: 'bank_transfer', label: 'Transfer Bank', icon: Icons.account_balance_rounded),
    _PaymentMethod(id: 'gopay', label: 'GoPay', icon: Icons.account_balance_wallet_rounded),
    _PaymentMethod(id: 'ovo_dana', label: 'OVO / DANA', icon: Icons.wallet_rounded),
    _PaymentMethod(id: 'card', label: 'Kartu Kredit / Debit', icon: Icons.credit_card_rounded),
  ];

  int _step = 0; // 0 = durasi, 1 = metode bayar, 2 = ringkasan
  int _selectedPlanIndex = 1; // default ke opsi 3 bulan
  int _selectedPaymentIndex = 0;
  bool _isActivating = false;

  final _rupiah = NumberFormat.decimalPattern('id');

  String _formatRupiah(int amount) => 'Rp${_rupiah.format(amount)}';

  DateTime _computeExpiry(int months) {
    final now = DateTime.now();
    return DateTime(now.year, now.month + months, now.day, now.hour, now.minute, now.second);
  }

  void _nextStep() {
    if (_step < 2) {
      setState(() => _step += 1);
    }
  }

  void _prevStep() {
    if (_step > 0) {
      setState(() => _step -= 1);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _activatePremium() async {
    final plan = _plans[_selectedPlanIndex];
    final expiresAt = _computeExpiry(plan.months);

    setState(() => _isActivating = true);

    try {
      final result = await Supabase.instance.client
          .from('family_room')
          .update({
            'is_premium': true,
            'premium_expires_at': expiresAt.toIso8601String(),
          })
          .eq('id_room', widget.roomId)
          .select();

      if (result.isEmpty) {
        throw Exception('Gagal mengaktifkan premium (cek izin RLS)');
      }

      if (!mounted) return;

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(color: gold, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded, color: Colors.white, size: 30),
              ),
              const SizedBox(height: 14),
              Text(
                'Premium Aktif!',
                style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'Berlaku sampai ${DateFormat('d MMMM yyyy', 'id').format(expiresAt)}',
                textAlign: TextAlign.center,
                style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
              ),
            ],
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(backgroundColor: brown, foregroundColor: Colors.white),
                child: Text('Selesai', style: GoogleFonts.kanit(fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      );

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengaktifkan premium: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isActivating = false);
    }
  }

  // ============================================================
  // STEP 0 -- Pilih durasi
  // ============================================================
  Widget _buildStepDuration() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Pilih Durasi', style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          'Semakin lama durasi, semakin hemat per bulannya.',
          style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
        ),
        const SizedBox(height: 14),
        ...List.generate(_plans.length, (index) {
          final plan = _plans[index];
          final isSelected = _selectedPlanIndex == index;
          final perMonth = (plan.totalPrice / plan.months).round();

          return GestureDetector(
            onTap: () => setState(() => _selectedPlanIndex = index),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isSelected ? cream : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: isSelected ? brown : Colors.grey.shade200, width: isSelected ? 1.5 : 1),
              ),
              child: Row(
                children: [
                  Icon(
                    isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: isSelected ? brown : Colors.grey.shade400,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              plan.label,
                              style: GoogleFonts.kanit(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black87),
                            ),
                            if (plan.badge != null) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: gold,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  plan.badge!,
                                  style: GoogleFonts.kanit(fontSize: 8.5, fontWeight: FontWeight.w700, color: Colors.white),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_formatRupiah(perMonth)}/bulan',
                          style: GoogleFonts.kanit(fontSize: 10, color: Colors.black45),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _formatRupiah(plan.totalPrice),
                    style: GoogleFonts.kanit(fontSize: 13, fontWeight: FontWeight.w700, color: brown),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildStepPayment() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Metode Pembayaran', style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          'Pilih metode pembayaran yang ingin digunakan.',
          style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
        ),
        const SizedBox(height: 14),
        ...List.generate(_paymentMethods.length, (index) {
          final method = _paymentMethods[index];
          final isSelected = _selectedPaymentIndex == index;

          return GestureDetector(
            onTap: () => setState(() => _selectedPaymentIndex = index),
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isSelected ? cream : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: isSelected ? brown : Colors.grey.shade200, width: isSelected ? 1.5 : 1),
              ),
              child: Row(
                children: [
                  Icon(
                    isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                    color: isSelected ? brown : Colors.grey.shade400,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Icon(method.icon, size: 20, color: brown),
                  const SizedBox(width: 10),
                  Text(
                    method.label,
                    style: GoogleFonts.kanit(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 4),
        Text(
          'Pembayaran belum aktif -- pilihan ini cuma buat simulasi/testing.',
          style: GoogleFonts.kanit(fontSize: 9.5, color: Colors.black38),
        ),
      ],
    );
  }

  Widget _buildStepSummary() {
    final plan = _plans[_selectedPlanIndex];
    final method = _paymentMethods[_selectedPaymentIndex];
    final expiresAt = _computeExpiry(plan.months);

    Widget row(String label, String value, {bool bold = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: GoogleFonts.kanit(fontSize: 11.5, color: Colors.black54)),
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
        Text('Ringkasan', style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 3)),
            ],
          ),
          child: Column(
            children: [
              row('Room', widget.roomName),
              row('Paket', plan.label),
              row('Metode Bayar', method.label),
              row('Aktif sampai', DateFormat('d MMMM yyyy', 'id').format(expiresAt)),
              const Divider(height: 20),
              row('Total Bayar', _formatRupiah(plan.totalPrice), bold: true),
            ],
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          height: 46,
          child: ElevatedButton(
            onPressed: _isActivating ? null : _activatePremium,
            style: ElevatedButton.styleFrom(
              backgroundColor: gold,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _isActivating
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Text(
                    'Bayar & Aktifkan Premium',
                    style: GoogleFonts.kanit(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildStepDots() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(3, (index) {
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
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                        child: const Icon(Icons.chevron_left_rounded, size: 20, color: brown),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  width: 68,
                  height: 68,
                  decoration: const BoxDecoration(color: gold, shape: BoxShape.circle),
                  child: const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 34),
                ),
                const SizedBox(height: 14),
                Text(
                  'Room "${widget.roomName}" sudah penuh',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.black87),
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: cream, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, size: 18, color: brown),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Cuma orang tua yang bisa upgrade room ini ke Premium. Minta salah satu orang tua buat upgrade ya.',
                          style: GoogleFonts.kanit(fontSize: 11, color: Colors.black87, height: 1.4),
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
              decoration: const BoxDecoration(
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
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.chevron_left_rounded, size: 20, color: brown),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            'Upgrade Premium',
                            style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.black87),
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
                child: _step == 0
                    ? _buildStepDuration()
                    : _step == 1
                        ? _buildStepPayment()
                        : _buildStepSummary(),
              ),
            ),

            if (_step < 2)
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
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Lanjut', style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}