import 'package:web_socket_channel/web_socket_channel.dart';
import 'socket_connector_stub.dart'
    if (dart.library.html) 'socket_connector_web.dart'
    if (dart.library.io) 'socket_connector_io.dart' as implementation;

WebSocketChannel connectMoonrakerSocket(Uri uri) => implementation.connectMoonrakerSocket(uri);
