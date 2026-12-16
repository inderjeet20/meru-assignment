import 'package:connectivity_plus/connectivity_plus.dart';

/// Whether the device has a network interface. This does not prove the server
/// is reachable, so callers must still handle [Exception]s from requests.
abstract interface class NetworkInfo {
  Future<bool> get isOnline;

  /// Emits only when the online/offline state changes.
  Stream<bool> get onStatusChange;
}

class ConnectivityNetworkInfo implements NetworkInfo {
  ConnectivityNetworkInfo(this._connectivity);

  final Connectivity _connectivity;

  @override
  Future<bool> get isOnline async =>
      _isConnected(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get onStatusChange =>
      _connectivity.onConnectivityChanged.map(_isConnected).distinct();

  static bool _isConnected(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);
}
