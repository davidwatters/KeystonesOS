class PrinterProfile {
  const PrinterProfile({required this.id, required this.name, required this.baseUrl});

  final String id;
  final String name;
  final String baseUrl;

  Uri get httpBase {
    var value = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'http://$value';
    }
    return Uri.parse(value);
  }

  Uri get websocketUri {
    final base = httpBase;
    final cleanPath = base.path.replaceAll(RegExp(r'/+$'), '');
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '$cleanPath/websocket',
      query: null,
      fragment: null,
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'baseUrl': baseUrl};

  factory PrinterProfile.fromJson(Map<String, dynamic> json) => PrinterProfile(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Printer',
        baseUrl: json['baseUrl']?.toString() ?? '',
      );
}
