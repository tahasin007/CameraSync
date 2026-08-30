abstract interface class ConnectivityRepository {
  Stream<dynamic> get changes;
  Future<bool> get isConnected;
}
