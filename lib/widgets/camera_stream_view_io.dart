import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Dependency-free MJPEG viewer for Android, Windows, Linux, and macOS.
///
/// It reads the HTTP response as bytes and extracts JPEG images by their
/// standard SOI (FFD8) and EOI (FFD9) markers. This works with Crowsnest,
/// ustreamer, camera-streamer, and mjpg-streamer URLs.
class CameraStreamView extends StatefulWidget {
  const CameraStreamView({
    super.key,
    required this.url,
    required this.reloadKey,
    this.fit = BoxFit.contain,
    this.errorBuilder,
    this.showControls = true,
  });

  final String url;
  final int reloadKey;
  final BoxFit fit;
  final Widget Function(BuildContext context, Object error)? errorBuilder;
  final bool showControls;

  @override
  State<CameraStreamView> createState() => _CameraStreamViewState();
}

class _CameraStreamViewState extends State<CameraStreamView> {
  HttpClient? _client;
  StreamSubscription<List<int>>? _subscription;
  Timer? _reconnectTimer;
  Timer? _fpsTimer;

  Uint8List? _frame;
  Object? _error;
  bool _connecting = true;
  bool _controlsVisible = true;
  int _generation = 0;
  int _quarterTurns = 0;
  int _framesThisSecond = 0;
  int _fps = 0;

  final List<int> _buffer = <int>[];

  @override
  void initState() {
    super.initState();
    _fpsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _fps = _framesThisSecond;
        _framesThisSecond = 0;
      });
    });
    _connect();
  }

  @override
  void didUpdateWidget(covariant CameraStreamView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.reloadKey != widget.reloadKey) {
      _connect();
    }
  }

  Future<void> _connect() async {
    final generation = ++_generation;
    _reconnectTimer?.cancel();
    await _subscription?.cancel();
    _subscription = null;
    _client?.close(force: true);
    _client = null;
    _buffer.clear();

    if (mounted) {
      setState(() {
        _connecting = true;
        _error = null;
      });
    }

    try {
      final uri = Uri.parse(widget.url.trim());
      if (uri.scheme != 'http' && uri.scheme != 'https') {
        throw FormatException('Camera URL must begin with http:// or https://');
      }

      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10)
        ..idleTimeout = const Duration(seconds: 20);
      _client = client;

      final request = await client.getUrl(uri);
      request.followRedirects = true;
      request.maxRedirects = 5;
      request.headers.set(HttpHeaders.acceptHeader, 'multipart/x-mixed-replace,image/jpeg,*/*');
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');

      if (uri.userInfo.isNotEmpty) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Basic ${base64Encode(utf8.encode(uri.userInfo))}',
        );
      }

      final response = await request.close().timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'Camera returned HTTP ${response.statusCode} ${response.reasonPhrase ?? ''}'.trim(),
          uri: uri,
        );
      }
      if (generation != _generation) return;

      if (mounted) {
        setState(() {
          _connecting = false;
          _error = null;
        });
      }

      _subscription = response.listen(
        (chunk) {
          if (generation != _generation) return;
          _buffer.addAll(chunk);
          _extractFrames();
        },
        onError: (Object error, StackTrace stack) {
          if (generation != _generation) return;
          _handleStreamEnd(error);
        },
        onDone: () {
          if (generation != _generation) return;
          _handleStreamEnd(StateError('Camera stream ended'));
        },
        cancelOnError: true,
      );
    } catch (error) {
      if (generation != _generation) return;
      _handleStreamEnd(error);
    }
  }

  void _extractFrames() {
    // Keep memory bounded if a server sends unexpected data.
    if (_buffer.length > 8 * 1024 * 1024) {
      final lastSoi = _lastMarker(_buffer, 0xff, 0xd8);
      if (lastSoi > 0) {
        _buffer.removeRange(0, lastSoi);
      } else {
        _buffer.clear();
      }
    }

    while (true) {
      final start = _marker(_buffer, 0xff, 0xd8, 0);
      if (start < 0) {
        if (_buffer.length > 1) {
          final keepLast = _buffer.last == 0xff;
          _buffer
            ..clear()
            ..addAll(keepLast ? const [0xff] : const []);
        }
        return;
      }

      if (start > 0) _buffer.removeRange(0, start);
      final end = _marker(_buffer, 0xff, 0xd9, 2);
      if (end < 0) return;

      final bytes = Uint8List.fromList(_buffer.sublist(0, end + 2));
      _buffer.removeRange(0, end + 2);
      _framesThisSecond++;

      if (mounted) {
        setState(() {
          _frame = bytes;
          _connecting = false;
          _error = null;
        });
      }
    }
  }

  int _marker(List<int> bytes, int first, int second, int from) {
    for (var i = from; i < bytes.length - 1; i++) {
      if (bytes[i] == first && bytes[i + 1] == second) return i;
    }
    return -1;
  }

  int _lastMarker(List<int> bytes, int first, int second) {
    for (var i = bytes.length - 2; i >= 0; i--) {
      if (bytes[i] == first && bytes[i + 1] == second) return i;
    }
    return -1;
  }

  void _handleStreamEnd(Object error) {
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _error = error;
    });
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), _connect);
  }

  void _showSnapshot() {
    final frame = _frame;
    if (frame == null) return;
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 0.5,
              maxScale: 6,
              child: RotatedBox(
                quarterTurns: _quarterTurns,
                child: Image.memory(frame, fit: BoxFit.contain, gaplessPlayback: true),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton.filledTonal(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
                tooltip: 'Close snapshot',
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showFullscreen() {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: CameraStreamView(
                  url: widget.url,
                  reloadKey: widget.reloadKey,
                  fit: BoxFit.contain,
                ),
              ),
              Positioned(
                left: 8,
                top: 8,
                child: IconButton.filledTonal(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                  tooltip: 'Exit fullscreen',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _generation++;
    _reconnectTimer?.cancel();
    _fpsTimer?.cancel();
    _subscription?.cancel();
    _client?.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    final error = _error;

    if (frame == null && error != null) {
      return widget.errorBuilder?.call(context, error) ??
          _DefaultCameraError(error: error, reconnect: _connect);
    }

    return GestureDetector(
      onTap: () => setState(() => _controlsVisible = !_controlsVisible),
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (frame != null)
              InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: RotatedBox(
                    quarterTurns: _quarterTurns,
                    child: Image.memory(
                      frame,
                      fit: widget.fit,
                      gaplessPlayback: true,
                      filterQuality: FilterQuality.low,
                    ),
                  ),
                ),
              )
            else
              const Center(child: CircularProgressIndicator()),
            if (_connecting && frame != null)
              const Positioned(
                left: 12,
                bottom: 12,
                child: Chip(
                  avatar: SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  label: Text('Connecting'),
                ),
              ),
            if (widget.showControls && _controlsVisible)
              Positioned(
                right: 8,
                top: 8,
                child: Wrap(
                  spacing: 6,
                  children: [
                    Chip(label: Text('$_fps FPS')),
                    IconButton.filledTonal(
                      onPressed: frame == null ? null : _showSnapshot,
                      icon: const Icon(Icons.photo_camera),
                      tooltip: 'Freeze snapshot',
                    ),
                    IconButton.filledTonal(
                      onPressed: () => setState(() => _quarterTurns = (_quarterTurns + 1) % 4),
                      icon: const Icon(Icons.rotate_90_degrees_cw),
                      tooltip: 'Rotate camera',
                    ),
                    IconButton.filledTonal(
                      onPressed: _connect,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Reconnect camera',
                    ),
                    IconButton.filledTonal(
                      onPressed: _showFullscreen,
                      icon: const Icon(Icons.fullscreen),
                      tooltip: 'Fullscreen',
                    ),
                  ],
                ),
              ),
            if (error != null && frame != null)
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Material(
                  color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      'Stream interrupted. Reconnecting…  $error',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DefaultCameraError extends StatelessWidget {
  const _DefaultCameraError({required this.error, required this.reconnect});

  final Object error;
  final VoidCallback reconnect;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_off, size: 48),
            const SizedBox(height: 10),
            Text('Camera stream could not be loaded.\n$error', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: reconnect,
              icon: const Icon(Icons.refresh),
              label: const Text('Reconnect'),
            ),
          ],
        ),
      ),
    );
  }
}
