abstract interface class ConnectivityRepository {
  /// Emits whether the device is connected each time the network changes.
  Stream<bool> get changes;
  Future<bool> get isConnected;
}
