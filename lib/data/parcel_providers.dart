import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:locket_note/data/parcel_repository.dart';
import 'package:locket_note/models/parcel_order.dart';

/// Provider for local ParcelRepository instance.
final parcelRepositoryProvider = Provider<ParcelRepository>((ref) {
  return ParcelRepository();
});

/// Reactive signal stream provider that ticks when parcel data is added, updated, or wiped.
final parcelUpdateSignalProvider = StreamProvider.autoDispose<void>((ref) {
  return ParcelRepository.changes;
});

/// Provides the list of pending parcel orders ("Đang chờ").
final pendingParcelOrdersProvider = FutureProvider.autoDispose<List<ParcelOrder>>((ref) async {
  ref.watch(parcelUpdateSignalProvider);
  final repo = ref.watch(parcelRepositoryProvider);
  return repo.getPendingOrders();
});

/// Provides the list of checked parcel orders ("Đã check").
final checkedParcelOrdersProvider = FutureProvider.autoDispose<List<ParcelOrder>>((ref) async {
  ref.watch(parcelUpdateSignalProvider);
  final repo = ref.watch(parcelRepositoryProvider);
  return repo.getCheckedOrders();
});

/// Provides the count of pending orders for badge display on TodayScreen tile.
final pendingOrdersCountProvider = FutureProvider.autoDispose<int>((ref) async {
  ref.watch(parcelUpdateSignalProvider);
  final repo = ref.watch(parcelRepositoryProvider);
  return repo.getPendingOrdersCount();
});
