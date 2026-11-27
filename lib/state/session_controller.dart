import 'package:flutter/foundation.dart';

import '../models.dart';

/// Guarda el usuario que inició el turno actual para aplicar permisos.
class SessionController extends ChangeNotifier {
  AppUser? _user;

  AppUser? get user => _user;

  /// Verdadero si el usuario activo es administrador.
  bool get isAdmin => _user?.isAdmin ?? false;

  String get username => _user?.username ?? '';

  void signIn(AppUser user) {
    _user = user;
    notifyListeners();
  }

  void signOut() {
    _user = null;
    notifyListeners();
  }
}
