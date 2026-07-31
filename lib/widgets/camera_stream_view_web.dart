// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

class CameraStreamView extends StatefulWidget {
  const CameraStreamView({
    super.key,
    required this.url,
    required this.reloadKey,
    this.fit = BoxFit.contain,
    this.errorBuilder,
  });

  final String url;
  final int reloadKey;
  final BoxFit fit;
  final Widget Function(BuildContext context, Object error)? errorBuilder;

  @override
  State<CameraStreamView> createState() => _CameraStreamViewState();
}

class _CameraStreamViewState extends State<CameraStreamView> {
  late String _viewType;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _registerView();
  }

  @override
  void didUpdateWidget(covariant CameraStreamView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.reloadKey != widget.reloadKey) {
      _registerView();
    }
  }

  void _registerView() {
    _error = null;
    _viewType = 'keystones-camera-${DateTime.now().microsecondsSinceEpoch}-${widget.reloadKey}';

    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final image = html.ImageElement()
        ..src = widget.url
        ..alt = 'KeystonesOS camera stream'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.display = 'block'
        ..style.objectFit = _objectFit(widget.fit)
        ..style.backgroundColor = 'transparent';

      image.onError.listen((event) {
        if (!mounted) return;
        setState(() {
          _error = StateError('Browser image element could not load ${widget.url}');
        });
      });

      return image;
    });

    if (mounted) setState(() {});
  }

  String _objectFit(BoxFit fit) {
    return switch (fit) {
      BoxFit.cover => 'cover',
      BoxFit.fill => 'fill',
      BoxFit.fitHeight => 'contain',
      BoxFit.fitWidth => 'contain',
      BoxFit.none => 'none',
      BoxFit.scaleDown => 'scale-down',
      BoxFit.contain => 'contain',
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return widget.errorBuilder?.call(context, _error!) ??
          Center(child: Text('Camera stream could not be loaded.\n$_error'));
    }
    return HtmlElementView(viewType: _viewType);
  }
}
