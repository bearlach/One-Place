import 'package:flutter/foundation.dart';

/// Dipakai untuk memberi tahu HomeScreen bahwa data room berubah
/// (create / join / keluar / pindah admin).
///
/// HomeScreen dibuat sekali di MainNavigationScreen sehingga tetap hidup
/// walaupun user berpindah halaman. Tanpa notifier ini, room baru tidak
/// pernah muncul sampai aplikasi di-restart.
class RoomRefreshNotifier {
  RoomRefreshNotifier._();

  static final ValueNotifier<int> instance = ValueNotifier<int>(0);

  static void bump() => instance.value++;
}
