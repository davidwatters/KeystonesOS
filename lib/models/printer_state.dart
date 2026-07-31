enum PrinterConnection { disconnected, connecting, connected, error }

class TemperatureReading {
  const TemperatureReading({this.actual = 0, this.target = 0, this.power = 0});
  final double actual;
  final double target;
  final double power;

  TemperatureReading merge(Map<dynamic, dynamic> data) => TemperatureReading(
        actual: data.containsKey('temperature') ? _toDouble(data['temperature']) : actual,
        target: data.containsKey('target') ? _toDouble(data['target']) : target,
        power: data.containsKey('power') ? _toDouble(data['power']) : power,
      );
}


class FanReading {
  const FanReading({
    required this.objectName,
    required this.displayName,
    this.speed = 0,
    this.rpm,
    this.controllable = true,
  });

  final String objectName;
  final String displayName;
  final double speed;
  final double? rpm;
  final bool controllable;

  FanReading merge(Map<dynamic, dynamic> data) => FanReading(
        objectName: objectName,
        displayName: displayName,
        speed: data.containsKey('speed') ? _toDouble(data['speed']).clamp(0.0, 1.0).toDouble() : speed,
        rpm: data.containsKey('rpm') && data['rpm'] != null ? _toDouble(data['rpm']) : rpm,
        controllable: controllable,
      );
}

class ScrewTiltResult {
  const ScrewTiltResult({required this.name, required this.x, required this.y, required this.z, required this.sign, required this.adjust, required this.isBase});
  final String name;
  final double x;
  final double y;
  final double z;
  final String sign;
  final String adjust;
  final bool isBase;
}

class BedMeshState {
  const BedMeshState({this.profileName = '', this.meshMin = const [0, 0], this.meshMax = const [0, 0], this.matrix = const []});
  final String profileName;
  final List<double> meshMin;
  final List<double> meshMax;
  final List<List<double>> matrix;
  bool get hasMesh => matrix.isNotEmpty && matrix.any((row) => row.isNotEmpty);
}

class PrinterState {
  const PrinterState({
    this.connection = PrinterConnection.disconnected,
    this.connectionMessage = 'Disconnected',
    this.klippyState = 'unknown',
    this.klippyMessage = '',
    this.moonrakerVersion = '',
    this.klipperVersion = '',
    this.extruder = const TemperatureReading(),
    this.bed = const TemperatureReading(),
    this.printState = 'standby',
    this.filename = '',
    this.progress = 0,
    this.printDuration = 0,
    this.position = const [0, 0, 0, 0],
    this.homedAxes = '',
    this.availableObjects = const <String>{},
    this.lastEvent = '',
    this.screwResults = const [],
    this.bedMesh = const BedMeshState(),
    this.fans = const <String, FanReading>{},
  });

  final PrinterConnection connection;
  final String connectionMessage;
  final String klippyState;
  final String klippyMessage;
  final String moonrakerVersion;
  final String klipperVersion;
  final TemperatureReading extruder;
  final TemperatureReading bed;
  final String printState;
  final String filename;
  final double progress;
  final double printDuration;
  final List<double> position;
  final String homedAxes;
  final Set<String> availableObjects;
  final String lastEvent;
  final List<ScrewTiltResult> screwResults;
  final BedMeshState bedMesh;
  final Map<String, FanReading> fans;

  bool get isConnected => connection == PrinterConnection.connected;
  bool get isReady => isConnected && klippyState == 'ready';

  PrinterState copyWith({
    PrinterConnection? connection, String? connectionMessage, String? klippyState,
    String? klippyMessage, String? moonrakerVersion, String? klipperVersion,
    TemperatureReading? extruder, TemperatureReading? bed, String? printState,
    String? filename, double? progress, double? printDuration, List<double>? position,
    String? homedAxes, Set<String>? availableObjects, String? lastEvent,
    List<ScrewTiltResult>? screwResults, BedMeshState? bedMesh,
    Map<String, FanReading>? fans,
  }) => PrinterState(
    connection: connection ?? this.connection,
    connectionMessage: connectionMessage ?? this.connectionMessage,
    klippyState: klippyState ?? this.klippyState,
    klippyMessage: klippyMessage ?? this.klippyMessage,
    moonrakerVersion: moonrakerVersion ?? this.moonrakerVersion,
    klipperVersion: klipperVersion ?? this.klipperVersion,
    extruder: extruder ?? this.extruder, bed: bed ?? this.bed,
    printState: printState ?? this.printState, filename: filename ?? this.filename,
    progress: progress ?? this.progress, printDuration: printDuration ?? this.printDuration,
    position: position ?? this.position, homedAxes: homedAxes ?? this.homedAxes,
    availableObjects: availableObjects ?? this.availableObjects,
    lastEvent: lastEvent ?? this.lastEvent,
    screwResults: screwResults ?? this.screwResults,
    bedMesh: bedMesh ?? this.bedMesh,
    fans: fans ?? this.fans,
  );
}

double _toDouble(dynamic value) => value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
