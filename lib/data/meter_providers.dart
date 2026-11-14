import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/meter.dart';
import '../models/meter_reading.dart';
import '../services/auth_service.dart';
import 'expense_providers.dart';
import 'meter_repository.dart';

/// Scoped MeterRepository provider based on authState and activeLedgerId.
final meterRepositoryProvider = Provider<MeterRepository>((ref) {
  final user = ref.watch(authStateProvider).value;
  final activeId = ref.watch(activeLedgerIdProvider);
  return MeterRepository(
    uid: user?.uid,
    ledgerId: activeId.isNotEmpty
        ? activeId
        : (user != null ? 'personal_${user.uid}' : null),
  );
});

/// Reactive signal stream provider that ticks when meter data is modified.
final meterUpdateSignalProvider = StreamProvider.autoDispose<void>((ref) {
  return MeterRepository.changes;
});

/// Provides the list of meters for the currently active ledger.
final activeLedgerMetersProvider = FutureProvider.autoDispose<List<Meter>>((ref) async {
  ref.watch(meterUpdateSignalProvider);
  final repo = ref.watch(meterRepositoryProvider);
  return repo.getMeters();
});

/// Provides a single meter by ID.
final meterDetailProvider = FutureProvider.autoDispose.family<Meter?, String>((ref, meterId) async {
  ref.watch(meterUpdateSignalProvider);
  final repo = ref.watch(meterRepositoryProvider);
  return repo.getMeterById(meterId);
});

/// Provides the list of readings for a specific meter.
final meterReadingsProvider = FutureProvider.autoDispose.family<List<MeterReading>, String>((ref, meterId) async {
  ref.watch(meterUpdateSignalProvider);
  final repo = ref.watch(meterRepositoryProvider);
  return repo.getReadingsForMeter(meterId);
});

/// Provides the most recent confirmed reading for a specific meter.
final lastConfirmedReadingProvider = FutureProvider.autoDispose.family<MeterReading?, String>((ref, meterId) async {
  ref.watch(meterUpdateSignalProvider);
  final repo = ref.watch(meterRepositoryProvider);
  return repo.getLastConfirmedReading(meterId);
});
