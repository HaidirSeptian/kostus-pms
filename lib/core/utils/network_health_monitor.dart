import 'dart:async';

/// Status kesehatan koneksi aplikasi ke server Supabase.
enum NetworkHealthState {
  /// Terhubung normal.
  online,

  /// Permintaan terakhir mengalami timeout (jaringan lambat).
  timeout,

  /// Koneksi internet terputus / gagal menghubungi server.
  offline,
}

/// Monitor ringan lintas lapisan (Repository, Storage, dan Realtime WebSocket)
/// untuk mendeteksi gangguan jaringan/timeout dan memulihkan status otomatis
/// begitu koneksi kembali normal.
class NetworkHealthMonitor {
  NetworkHealthMonitor._();

  static final NetworkHealthMonitor instance = NetworkHealthMonitor._();

  final StreamController<NetworkHealthState> _controller =
      StreamController<NetworkHealthState>.broadcast();

  NetworkHealthState _current = NetworkHealthState.online;

  NetworkHealthState get current => _current;
  Stream<NetworkHealthState> get stream => _controller.stream;

  void reportOnline() => _update(NetworkHealthState.online);

  void reportOffline() => _update(NetworkHealthState.offline);

  void reportTimeout() => _update(NetworkHealthState.timeout);

  void reportErrorCode(String? code) {
    if (code == 'network') {
      reportOffline();
    } else if (code == 'timeout') {
      reportTimeout();
    }
  }

  void _update(NetworkHealthState next) {
    if (_current == next) return;
    _current = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }
}
