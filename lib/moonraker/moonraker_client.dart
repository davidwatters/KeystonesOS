import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/printer_profile.dart';
import '../models/printer_file.dart';
import '../models/printer_state.dart';
import 'connectors/socket_connector.dart';

class MoonrakerClient extends ChangeNotifier {
  MoonrakerClient(this.profile);

  final PrinterProfile profile;
  PrinterState _state = const PrinterState();
  PrinterState get state => _state;

  WebSocketChannel? _socket;
  StreamSubscription<dynamic>? _socketSubscription;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;
  final Map<int, Completer<dynamic>> _pending = {};
  final List<String> _consoleLines = [];
  List<String> get consoleLines => List.unmodifiable(_consoleLines);
  int _nextId = 1;
  bool _manualDisconnect = false;
  bool _initializing = false;

  Future<void> connect() async {
    if (_state.connection == PrinterConnection.connecting ||
        _state.connection == PrinterConnection.connected) {
      return;
    }

    _manualDisconnect = false;
    _reconnectTimer?.cancel();
    _setState(_state.copyWith(
      connection: PrinterConnection.connecting,
      connectionMessage: 'Opening ${profile.websocketUri}',
      lastEvent: 'Connecting',
    ));

    try {
      final socket = connectMoonrakerSocket(profile.websocketUri);
      _socket = socket;
      await socket.ready.timeout(const Duration(seconds: 10));
      _socketSubscription = socket.stream.listen(
        _onSocketMessage,
        onError: (Object error, StackTrace stack) => _handleDisconnect('WebSocket error: $error'),
        onDone: () => _handleDisconnect('WebSocket closed'),
        cancelOnError: false,
      );
      _setState(_state.copyWith(
        connection: PrinterConnection.connected,
        connectionMessage: 'Connected',
        lastEvent: 'WebSocket connected',
      ));
      await _initializeConnection();
      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) async {
        try {
          await rpc('server.info');
        } catch (_) {}
      });
    } catch (error) {
      _handleDisconnect('Connect failed: $error');
    }
  }

  Future<void> _initializeConnection() async {
    if (_initializing) return;
    _initializing = true;
    try {
      final server = _asMap(await rpc('server.info'));
      final printer = _asMap(await rpc('printer.info'));
      _setState(_state.copyWith(
        moonrakerVersion: server['moonraker_version']?.toString() ?? '',
        klippyState: printer['state']?.toString() ?? 'unknown',
        klippyMessage: printer['state_message']?.toString() ?? '',
        klipperVersion: printer['software_version']?.toString() ?? '',
        lastEvent: 'Moonraker information received',
      ));

      if (_state.klippyState == 'ready') {
        await _discoverAndSubscribe();
      } else {
        _setState(_state.copyWith(
          connectionMessage: 'Connected; Klipper is ${_state.klippyState}',
        ));
      }
    } finally {
      _initializing = false;
    }
  }

  Future<void> _discoverAndSubscribe() async {
    final listResult = _asMap(await rpc('printer.objects.list'));
    final rawObjects = listResult['objects'];
    final available = rawObjects is List
        ? rawObjects.map((item) => item.toString()).toSet()
        : <String>{};

    final requested = <String, dynamic>{};
    void add(String object, List<String>? fields) {
      if (available.contains(object)) requested[object] = fields;
    }

    add('webhooks', ['state', 'state_message']);
    add('extruder', ['temperature', 'target', 'power']);
    add('heater_bed', ['temperature', 'target', 'power']);
    add('print_stats', ['state', 'filename', 'print_duration', 'total_duration', 'message']);
    add('virtual_sdcard', ['progress', 'is_active']);
    add('display_status', ['progress', 'message']);
    add('toolhead', ['position', 'homed_axes']);
    add('gcode_move', ['gcode_position', 'homing_origin', 'speed_factor', 'extrude_factor']);
    add('screws_tilt_adjust', null);
    add('bed_mesh', ['profile_name', 'mesh_min', 'mesh_max', 'probed_matrix', 'mesh_matrix']);

    final discoveredFans = <String, FanReading>{};
    for (final object in available) {
      final isMainFan = object == 'fan';
      final isGenericFan = object.startsWith('fan_generic ');
      if (!isMainFan && !isGenericFan) continue;
      requested[object] = ['speed', 'rpm'];
      final displayName = isMainFan
          ? 'Part cooling fan'
          : object.substring('fan_generic '.length).replaceAll('_', ' ');
      discoveredFans[object] = FanReading(
        objectName: object,
        displayName: displayName,
      );
    }

    final result = _asMap(await rpc('printer.objects.subscribe', params: {'objects': requested}));
    final status = result['status'];
    if (status is Map) _applyStatus(Map<String, dynamic>.from(status));

    _setState(_state.copyWith(
      availableObjects: available,
      fans: {
        ...discoveredFans,
        ..._state.fans,
      },
      connectionMessage: 'Connected and subscribed',
      lastEvent: 'Subscribed to ${requested.length} printer objects',
    ));
  }

  Future<dynamic> rpc(String method, {Map<String, dynamic>? params, Duration timeout = const Duration(seconds: 12)}) {
    final socket = _socket;
    if (socket == null || _state.connection != PrinterConnection.connected) {
      return Future.error(StateError('Printer is not connected'));
    }

    final id = _nextId++;
    final completer = Completer<dynamic>();
    _pending[id] = completer;
    socket.sink.add(jsonEncode({
      'jsonrpc': '2.0',
      'method': method,
      'params': params ?? const <String, dynamic>{},
      'id': id,
    }));

    Timer(timeout, () {
      final waiting = _pending.remove(id);
      if (waiting != null && !waiting.isCompleted) {
        waiting.completeError(TimeoutException('$method timed out'));
      }
    });
    return completer.future;
  }

  Future<Map<String, dynamic>> testHttp() async {
    final uri = profile.httpBase.resolve('/server/info');
    final response = await http.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('HTTP ${response.statusCode}: ${response.body}');
    }
    return _asMap(jsonDecode(response.body)['result']);
  }

  Future<void> runGcode(String script, {Duration timeout = const Duration(minutes: 10)}) async =>
      rpc('printer.gcode.script', params: {'script': script}, timeout: timeout);
  Future<void> home(String axes) => runGcode(axes == 'ALL' ? 'G28' : 'G28 $axes');

  Future<void> jog({required String axis, required double distance, int speed = 100}) =>
      runGcode('G91\nG0 $axis${distance.toStringAsFixed(2)} F${speed * 60}\nG90');

  Future<void> setTemperature(String heater, double target) => runGcode(
        heater == 'extruder' ? 'M104 S${target.round()}' : 'M140 S${target.round()}',
      );

  Future<void> setFanSpeed(String objectName, double speed) async {
    final normalized = speed.clamp(0.0, 1.0).toDouble();
    if (objectName == 'fan') {
      await runGcode('M106 S${(normalized * 255).round()}');
      return;
    }
    if (objectName.startsWith('fan_generic ')) {
      final fanName = objectName.substring('fan_generic '.length);
      await runGcode('SET_FAN_SPEED FAN=$fanName SPEED=${normalized.toStringAsFixed(3)}');
      return;
    }
    throw StateError('Fan $objectName is not manually controllable');
  }

  Future<void> pause() async => rpc('printer.print.pause');
  Future<void> resume() async => rpc('printer.print.resume');
  Future<void> cancelPrint() async => rpc('printer.print.cancel');
  Future<void> emergencyStop() async => rpc('printer.emergency_stop');
  Future<void> firmwareRestart() async => rpc('printer.firmware_restart');
  Future<void> motorsOff() => runGcode('M84');

  Future<List<PrinterFile>> listGcodeFiles() async {
    final uri = profile.httpBase.resolve('/server/files/list?root=gcodes');
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('HTTP ${response.statusCode}: ${response.body}');
    }
    final decoded = jsonDecode(response.body);
    final dynamic rawResult = decoded is Map ? decoded['result'] : decoded;
    // Moonraker returns the file list directly as the JSON-RPC/HTTP result array.
    // Keep compatibility with older wrappers that returned {"files": [...]}.
    final dynamic files = rawResult is List
        ? rawResult
        : rawResult is Map
            ? rawResult['files']
            : null;
    if (files is! List) {
      throw StateError('Unexpected file-list response: ${response.body}');
    }
    final output = <PrinterFile>[];
    for (final raw in files.whereType<Map>()) {
      final item = Map<String, dynamic>.from(raw);
      final path = item['path']?.toString() ?? '';
      if (path.isEmpty) continue;
      String? thumbnail;
      double estimated = 0;
      double filament = 0;
      try {
        final metadata = await getFileMetadata(path);
        final thumbs = metadata['thumbnails'];
        if (thumbs is List && thumbs.isNotEmpty) {
          final best = thumbs.whereType<Map>().toList()
            ..sort((a, b) => _toDouble(b['size']).compareTo(_toDouble(a['size'])));
          if (best.isNotEmpty) thumbnail = best.first['relative_path']?.toString();
        }
        estimated = _toDouble(metadata['estimated_time']);
        filament = _toDouble(metadata['filament_total']);
      } catch (_) {}
      output.add(PrinterFile(
        path: path,
        name: path.split('/').last,
        size: item['size'] is num ? (item['size'] as num).toInt() : 0,
        modified: _toDouble(item['modified']),
        thumbnailPath: thumbnail,
        estimatedTime: estimated,
        filamentTotal: filament,
      ));
    }
    output.sort((a, b) => b.modified.compareTo(a.modified));
    return output;
  }

  Future<Map<String, dynamic>> getFileMetadata(String filename) async {
    final uri = profile.httpBase.resolve('/server/files/metadata?filename=${Uri.encodeQueryComponent(filename)}');
    final response = await http.get(uri).timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('HTTP ${response.statusCode}: ${response.body}');
    }
    return _asMap(_asMap(jsonDecode(response.body))['result']);
  }

  Uri? thumbnailUri(PrinterFile file) {
    final thumb = file.thumbnailPath;
    if (thumb == null || thumb.isEmpty) return null;
    final folder = file.path.contains('/') ? file.path.substring(0, file.path.lastIndexOf('/') + 1) : '';
    return profile.httpBase.resolve('/server/files/gcodes/${Uri.encodeFull('$folder$thumb')}');
  }

  Future<void> pickAndUploadGcode() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['gcode', 'g', 'gco', 'ufp'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null) throw StateError('Could not read ${file.name}');
    final request = http.MultipartRequest('POST', profile.httpBase.resolve('/server/files/upload'));
    request.fields['root'] = 'gcodes';
    request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: file.name));
    final response = await request.send().timeout(const Duration(minutes: 5));
    final body = await response.stream.bytesToString();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Upload failed: HTTP ${response.statusCode}: $body');
    }
  }

  Future<void> deleteGcodeFile(String path) async {
    final uri = profile.httpBase.resolve('/server/files/gcodes/${Uri.encodeFull(path)}');
    final response = await http.delete(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Delete failed: HTTP ${response.statusCode}: ${response.body}');
    }
  }

  Future<void> startPrint(String filename) async =>
      rpc('printer.print.start', params: {'filename': filename});

  Future<Map<String, dynamic>> getHistoryTotals() async {
    final uri = profile.httpBase.resolve('/server/history/totals');
    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('History totals failed: HTTP ${response.statusCode}: ${response.body}');
    }
    final decoded = _asMap(jsonDecode(response.body));
    final result = _asMap(decoded['result']);
    final totals = result['job_totals'];
    if (totals is Map) return Map<String, dynamic>.from(totals);
    return result;
  }

  Future<List<Map<String, dynamic>>> listWebcams() async {
    final uri = profile.httpBase.resolve('/server/webcams/list');
    final response = await http.get(uri).timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Camera discovery failed: HTTP ${response.statusCode}: ${response.body}');
    }
    final decoded = _asMap(jsonDecode(response.body));
    final result = decoded['result'];
    final dynamic raw = result is Map ? result['webcams'] : result;
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).where((item) => item['enabled'] != false).toList();
  }

  String? cameraStreamUrl(Map<String, dynamic> camera) {
    final raw = camera['stream_url']?.toString().trim();
    if (raw == null || raw.isEmpty) return null;
    final parsed = Uri.tryParse(raw);
    if (parsed != null && parsed.hasScheme) return parsed.toString();

    final base = profile.httpBase;
    // Webcam proxy routes such as /webcam/?action=stream are normally served
    // by nginx on the printer host's standard HTTP/HTTPS port, not Moonraker's
    // API port. Constructing a fresh Uri avoids accidentally producing ':0'.
    final hostBase = Uri(
      scheme: base.scheme,
      host: base.host,
      path: '/',
    );
    return hostBase.resolve(raw.startsWith('/') ? raw.substring(1) : raw).toString();
  }

  void _onSocketMessage(dynamic raw) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is! Map) return;
      final message = Map<String, dynamic>.from(decoded);
      final id = message['id'];
      if (id is int) {
        final completer = _pending.remove(id);
        if (completer != null && !completer.isCompleted) {
          if (message['error'] != null) {
            final error = _asMap(message['error']);
            completer.completeError(StateError(
              error['message']?.toString() ?? message['error'].toString(),
            ));
          } else {
            completer.complete(message['result']);
          }
        }
        return;
      }

      final method = message['method']?.toString();
      final params = message['params'];
      if (method == 'notify_status_update' && params is List && params.isNotEmpty && params.first is Map) {
        _applyStatus(Map<String, dynamic>.from(params.first as Map));
      } else if (method == 'notify_klippy_ready') {
        _setState(_state.copyWith(klippyState: 'ready', klippyMessage: '', lastEvent: 'Klipper ready'));
        _discoverAndSubscribe().catchError((Object error) {
          _setState(_state.copyWith(connectionMessage: 'Subscribe failed: $error'));
        });
      } else if (method == 'notify_klippy_shutdown') {
        _setState(_state.copyWith(klippyState: 'shutdown', lastEvent: 'Klipper shutdown'));
      } else if (method == 'notify_klippy_disconnected') {
        _setState(_state.copyWith(klippyState: 'disconnected', lastEvent: 'Klipper disconnected'));
      } else if (method == 'notify_filelist_changed') {
        _setState(_state.copyWith(lastEvent: 'File list changed'));
      } else if (method == 'notify_gcode_response' && params is List && params.isNotEmpty) {
        final line = params.first.toString();
        _consoleLines.add(line);
        if (_consoleLines.length > 300) _consoleLines.removeAt(0);
        _setState(_state.copyWith(lastEvent: line));
      }
    } catch (error) {
      _setState(_state.copyWith(lastEvent: 'Message parse error: $error'));
    }
  }

  void _applyStatus(Map<String, dynamic> status) {
    var next = _state;
    final extruder = status['extruder'];
    if (extruder is Map) next = next.copyWith(extruder: next.extruder.merge(extruder));
    final bed = status['heater_bed'];
    if (bed is Map) next = next.copyWith(bed: next.bed.merge(bed));

    if (next.fans.isNotEmpty) {
      final updatedFans = Map<String, FanReading>.from(next.fans);
      var changed = false;
      for (final entry in next.fans.entries) {
        final value = status[entry.key];
        if (value is Map) {
          updatedFans[entry.key] = entry.value.merge(value);
          changed = true;
        }
      }
      if (changed) next = next.copyWith(fans: updatedFans);
    }

    final printStats = status['print_stats'];
    if (printStats is Map) {
      next = next.copyWith(
        printState: printStats['state']?.toString() ?? next.printState,
        filename: printStats['filename']?.toString() ?? next.filename,
        printDuration: _toDouble(printStats['print_duration']),
      );
    }

    final sd = status['virtual_sdcard'];
    if (sd is Map && sd.containsKey('progress')) {
      next = next.copyWith(progress: _toDouble(sd['progress']).clamp(0.0, 1.0));
    } else {
      final display = status['display_status'];
      if (display is Map && display.containsKey('progress')) {
        next = next.copyWith(progress: _toDouble(display['progress']).clamp(0.0, 1.0));
      }
    }

    final toolhead = status['toolhead'];
    if (toolhead is Map) {
      if (toolhead['position'] is List) {
        final position = (toolhead['position'] as List).map(_toDouble).toList();
        while (position.length < 4) {
          position.add(0);
        }
        next = next.copyWith(position: position.take(4).toList());
      }
      if (toolhead.containsKey('homed_axes')) {
        next = next.copyWith(homedAxes: toolhead['homed_axes']?.toString() ?? '');
      }
    }

    final screws = status['screws_tilt_adjust'];
    if (screws is Map && screws['results'] is Map) {
      final parsed = <ScrewTiltResult>[];
      (screws['results'] as Map).forEach((key, value) {
        if (value is! Map) return;
        final item = Map<String, dynamic>.from(value);
        parsed.add(ScrewTiltResult(
          name: key.toString(),
          x: _toDouble(item['x']), y: _toDouble(item['y']), z: _toDouble(item['z']),
          sign: item['sign']?.toString() ?? '', adjust: item['adjust']?.toString() ?? '00:00',
          isBase: item['is_base'] == true,
        ));
      });
      next = next.copyWith(screwResults: parsed);
    }

    final mesh = status['bed_mesh'];
    if (mesh is Map) {
      List<double> pair(dynamic value) {
        if (value is! List) return const [0, 0];
        final out = value.map(_toDouble).toList();
        while (out.length < 2) {
          out.add(0);
        }
        return out.take(2).toList();
      }
      List<List<double>> matrix(dynamic value) {
        if (value is! List) return const [];
        return value.whereType<List>().map((row) => row.map(_toDouble).toList()).toList();
      }
      final probed = matrix(mesh['probed_matrix']);
      final rendered = matrix(mesh['mesh_matrix']);
      next = next.copyWith(bedMesh: BedMeshState(
        profileName: mesh['profile_name']?.toString() ?? next.bedMesh.profileName,
        meshMin: mesh.containsKey('mesh_min') ? pair(mesh['mesh_min']) : next.bedMesh.meshMin,
        meshMax: mesh.containsKey('mesh_max') ? pair(mesh['mesh_max']) : next.bedMesh.meshMax,
        matrix: probed.isNotEmpty ? probed : rendered,
      ));
    }

    final webhooks = status['webhooks'];
    if (webhooks is Map) {
      next = next.copyWith(
        klippyState: webhooks['state']?.toString() ?? next.klippyState,
        klippyMessage: webhooks['state_message']?.toString() ?? next.klippyMessage,
      );
    }
    _setState(next);
  }

  Map<String, dynamic> _asMap(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  double _toDouble(dynamic value) => value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

  void _handleDisconnect(String reason) {
    _socketSubscription?.cancel();
    _socketSubscription = null;
    _socket?.sink.close();
    _socket = null;
    _heartbeatTimer?.cancel();
    for (final completer in _pending.values) {
      if (!completer.isCompleted) completer.completeError(StateError(reason));
    }
    _pending.clear();
    _setState(_state.copyWith(
      connection: PrinterConnection.error,
      connectionMessage: reason,
      lastEvent: reason,
    ));
    if (!_manualDisconnect) {
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(const Duration(seconds: 5), connect);
    }
  }

  Future<void> disconnect() async {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    await _socketSubscription?.cancel();
    await _socket?.sink.close();
    _socket = null;
    _setState(_state.copyWith(
      connection: PrinterConnection.disconnected,
      connectionMessage: 'Disconnected',
    ));
  }

  void _setState(PrinterState value) {
    _state = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _socketSubscription?.cancel();
    _socket?.sink.close();
    super.dispose();
  }
}
