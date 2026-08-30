import 'package:connectivity_plus/connectivity_plus.dart';

import '../../domain/repositories/connectivity_repository.dart';

class ConnectivityRepositoryImpl implements ConnectivityRepository {
  ConnectivityRepositoryImpl(this._connectivity);
  final Connectivity _connectivity;
  @override
  Stream<List<ConnectivityResult>> get changes =>
      _connectivity.onConnectivityChanged;
  @override
  Future<bool> get isConnected async =>
      !(await _connectivity.checkConnectivity()).contains(
        ConnectivityResult.none,
      );
}
