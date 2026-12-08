import 'package:flutter/foundation.dart';

import 'bdsl_api_client.dart';

enum BackendHealthState { checking, active, error }

class BackendStatusService extends ChangeNotifier {
  BackendStatusService._();

  static final BackendStatusService instance = BackendStatusService._();

  final _api = const BdslApiClient();

  BackendHealthState _state = BackendHealthState.checking;
  String _device = '';
  int _signVideos = 0;
  String? _errorMessage;
  bool _checking = false;

  BackendHealthState get state => _state;
  String get device => _device;
  int get signVideos => _signVideos;
  String? get errorMessage => _errorMessage;
  bool get isActive => _state == BackendHealthState.active;

  Future<bool> checkHealth() async {
    if (_checking) return isActive;
    _checking = true;
    _state = BackendHealthState.checking;
    _errorMessage = null;
    notifyListeners();

    try {
      final data = await _api.health();
      final ok = data['status'] == 'ok';
      _device = (data['device'] as String?) ?? 'CPU';
      _signVideos = (data['sign_videos'] as num?)?.toInt() ?? 0;
      _state = ok ? BackendHealthState.active : BackendHealthState.error;
      _errorMessage = ok ? null : 'Unexpected backend health response.';
      notifyListeners();
      return ok;
    } catch (error) {
      _state = BackendHealthState.error;
      _errorMessage = BdslApiClient.friendlyError(error);
      notifyListeners();
      return false;
    } finally {
      _checking = false;
    }
  }
}
