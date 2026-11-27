import 'package:flutter/foundation.dart';

import '../core/money.dart';
import '../models.dart';
import '../repositories.dart';

class BusinessSettingsController extends ChangeNotifier {
  BusinessSettingsController({required BusinessSettingsRepository repository})
    : _repository = repository;

  final BusinessSettingsRepository _repository;
  BusinessSettings _settings = const BusinessSettings();
  bool _loading = true;

  BusinessSettings get settings => _settings;
  bool get loading => _loading;

  /// Verdadero cuando ya se completó la configuración inicial del negocio.
  bool get isConfigured => _settings.isConfigured;

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    try {
      _settings = await _repository.getSettings();
      MoneyFormatSettings.configure(_settings);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> save(BusinessSettings settings) async {
    await _repository.save(settings);
    _settings = settings;
    MoneyFormatSettings.configure(settings);
    notifyListeners();
  }
}
