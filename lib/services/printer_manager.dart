import 'package:flutter/foundation.dart';
import '../models/printer_profile.dart';
import '../moonraker/moonraker_client.dart';
import 'profile_store.dart';

class PrinterManager extends ChangeNotifier {
  final ProfileStore _store = ProfileStore();
  final List<PrinterProfile> _profiles = [];
  final Map<String, MoonrakerClient> _clients = {};
  String? _selectedId;

  List<PrinterProfile> get profiles => List.unmodifiable(_profiles);
  String? get selectedId => _selectedId;
  PrinterProfile? get selectedProfile => _profiles.firstWhereOrNull((p) => p.id == _selectedId);
  MoonrakerClient? get selectedClient => _selectedId == null ? null : _clients[_selectedId!];

  Future<void> initialize() async {
    _profiles.addAll(await _store.load());
    for (final profile in _profiles) {
      _register(profile);
    }
    if (_profiles.isNotEmpty) {
      _selectedId = _profiles.first.id;
      for (final client in _clients.values) {
        client.connect();
      }
    }
    notifyListeners();
  }

  void _register(PrinterProfile profile) {
    final client = MoonrakerClient(profile);
    client.addListener(notifyListeners);
    _clients[profile.id] = client;
  }

  Future<void> addPrinter(String name, String baseUrl) async {
    final uri = PrinterProfile(id: 'check', name: name, baseUrl: baseUrl).httpBase;
    if (!uri.hasScheme || uri.host.isEmpty || uri.port == 0) {
      throw const FormatException('Enter an address such as http://10.0.0.31:7125');
    }
    final profile = PrinterProfile(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim().isEmpty ? uri.host : name.trim(),
      baseUrl: uri.toString(),
    );
    _profiles.add(profile);
    _register(profile);
    _selectedId = profile.id;
    await _store.save(_profiles);
    notifyListeners();
    await _clients[profile.id]!.connect();
  }

  Future<void> removePrinter(String id) async {
    final client = _clients.remove(id);
    client?.removeListener(notifyListeners);
    client?.dispose();
    _profiles.removeWhere((p) => p.id == id);
    if (_selectedId == id) _selectedId = _profiles.firstOrNull?.id;
    await _store.save(_profiles);
    notifyListeners();
  }

  void select(String id) {
    if (!_clients.containsKey(id)) return;
    _selectedId = id;
    notifyListeners();
    _clients[id]?.connect();
  }

  @override
  void dispose() {
    for (final client in _clients.values) {
      client.removeListener(notifyListeners);
      client.dispose();
    }
    super.dispose();
  }
}

extension _IterableNullable<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
  T? firstWhereOrNull(bool Function(T value) test) {
    for (final value in this) {
      if (test(value)) return value;
    }
    return null;
  }
}
