import 'package:flutter/foundation.dart';

import '../models.dart';
import '../repositories.dart';

/// Saldo del cajón de efectivo y su historial de movimientos.
class CashController extends ChangeNotifier {
  CashController({required CashRepository repository})
    : _repository = repository {
    _repository.changes.addListener(_onDataChanged);
  }

  final CashRepository _repository;

  int _balanceCents = 0;
  List<CashTransaction> _transactions = [];
  CashSession? _activeSession;
  List<CashSession> _sessions = [];
  Map<PaymentMethod, int> _salesByPaymentMethod = const {};
  bool _loading = false;
  Future<void>? _pendingRefresh;
  int _refreshGeneration = 0;
  bool _disposed = false;

  int get balanceCents => _balanceCents;
  bool get loading => _loading;
  List<CashTransaction> get transactions => List.unmodifiable(_transactions);
  CashSession? get activeSession => _activeSession;
  List<CashSession> get sessions => List.unmodifiable(_sessions);

  /// Total vendido en el turno abierto por forma de pago (efectivo, tarjeta,
  /// transferencia). El efectivo esperado en el cajón es [balanceCents].
  Map<PaymentMethod, int> get salesByPaymentMethod => _salesByPaymentMethod;

  int get salesTotalCents =>
      _salesByPaymentMethod.values.fold(0, (sum, value) => sum + value);

  void _onDataChanged() {
    if (_disposed) return;
    _pendingRefresh = refresh();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    final generation = ++_refreshGeneration;
    _loading = true;
    notifyListeners();
    try {
      final balance = await _repository.getBalance();
      if (_disposed || generation != _refreshGeneration) return;
      final transactions = await _repository.getTransactions();
      if (_disposed || generation != _refreshGeneration) return;
      final activeSession = await _repository.getActiveSession();
      if (_disposed || generation != _refreshGeneration) return;
      final sessions = await _repository.getSessions();
      if (_disposed || generation != _refreshGeneration) return;
      final salesByPaymentMethod = activeSession == null
          ? const <PaymentMethod, int>{}
          : await _repository.salesTotalsByPaymentMethod(activeSession.id);
      if (_disposed || generation != _refreshGeneration) return;
      _balanceCents = balance;
      _transactions = transactions;
      _activeSession = activeSession;
      _sessions = sessions;
      _salesByPaymentMethod = salesByPaymentMethod;
    } catch (error) {
      if (!_disposed) rethrow;
    } finally {
      if (!_disposed && generation == _refreshGeneration) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Fija el saldo inicial del día (apertura de caja).
  Future<void> openRegister(int amountCents) async {
    await _repository.add(kind: CashKind.apertura, amountCents: amountCents);
    await _waitForDataRefresh();
  }

  Future<CashSession> closeRegister(int countedCents) async {
    final session = await _repository.closeRegister(countedCents);
    await _waitForDataRefresh();
    return session;
  }

  /// Entra más efectivo al cajón.
  Future<void> ingress(int amountCents, {String? note}) async {
    await _repository.add(
      kind: CashKind.ingreso,
      amountCents: amountCents,
      note: note,
    );
    await _waitForDataRefresh();
  }

  /// Cuenta/retira efectivo del cajón.
  Future<void> withdraw(int amountCents, {String? note}) async {
    await _repository.add(
      kind: CashKind.retiro,
      amountCents: amountCents,
      note: note,
    );
    await _waitForDataRefresh();
  }

  Future<void> _waitForDataRefresh() async {
    await (_pendingRefresh ?? refresh());
  }

  @override
  void dispose() {
    _disposed = true;
    _repository.changes.removeListener(_onDataChanged);
    super.dispose();
  }
}
