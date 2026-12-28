import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

/// Announces changes to the upload queue.
///
/// The background worker runs in its own isolate, so it reaches the UI through
/// a named port. Without this, the UI would not show background uploads.
class QueueChangeBus {
  static const _portName = 'camera_sync_queue_changes';

  final _changes = StreamController<void>.broadcast();
  ReceivePort? _port;

  Stream<void> get changes => _changes.stream;

  void receiveFromBackground() {
    final port = _port = ReceivePort();
    IsolateNameServer.removePortNameMapping(_portName);
    IsolateNameServer.registerPortWithName(port.sendPort, _portName);
    port.listen((_) => _changes.add(null));
  }

  void notify() {
    _changes.add(null);
    if (_port == null) {
      IsolateNameServer.lookupPortByName(_portName)?.send(null);
    }
  }
}
