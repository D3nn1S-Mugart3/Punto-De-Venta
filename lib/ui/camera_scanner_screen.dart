import 'dart:async';
import 'dart:isolate';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../scanner/barcode_decoder.dart';
import 'app_theme.dart';

/// Escanea códigos de barras con la cámara del equipo en Windows.
///
/// Usa `camera_windows` (implementación de escritorio de `camera`) para la
/// vista previa y captura fotos periódicas que se decodifican con ZXing.
/// Devuelve el código leído al cerrarse con `Navigator.pop`.
class CameraScannerScreen extends StatefulWidget {
  const CameraScannerScreen({super.key});

  @override
  State<CameraScannerScreen> createState() => _CameraScannerScreenState();
}

class _CameraScannerScreenState extends State<CameraScannerScreen> {
  CameraController? _controller;
  Timer? _timer;
  bool _initializing = true;
  bool _scanning = false;
  bool _auto = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _initializing = false;
          _error = 'No se detectó ninguna cámara en el equipo.';
        });
        return;
      }
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      try {
        await controller.setFocusMode(FocusMode.auto);
      } catch (_) {
        // No soportado en Windows: la cámara queda en foco automático.
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initializing = false;
      });
      _startTimer();
    } catch (error) {
      setState(() {
        _initializing = false;
        _error = 'No se pudo iniciar la cámara: $error';
      });
    }
  }

  void _startTimer() {
    if (!_auto) return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 1300), (_) {
      if (mounted && !_scanning) _scan();
    });
  }

  Future<void> _scan() async {
    final controller = _controller;
    if (controller == null || _scanning) return;
    _scanning = true;
    setState(() {});

    try {
      final picture = await controller.takePicture();
      final bytes = await picture.readAsBytes();
      final code = await Isolate.run(() => BarcodeDecoder.decode(bytes));
      if (code != null && mounted) {
        Navigator.pop(context, code);
        return;
      }
    } catch (_) {
      // Intento fallido: se reintenta en el siguiente ciclo.
    } finally {
      _scanning = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Escáner por cámara'),
        leading: IconButton(
          icon: const Icon(LucideIcons.x),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.videoOff,
                size: 64,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(LucideIcons.arrowLeft),
                label: const Text('Volver a la venta'),
              ),
            ],
          ),
        ),
      );
    }

    if (_initializing) {
      return const Center(child: CircularProgressIndicator());
    }

    final controller = _controller!;
    final previewSize = controller.value.previewSize;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (previewSize != null)
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: previewSize.width,
                height: previewSize.height,
                child: CameraPreview(controller),
              ),
            ),
          )
        else
          Container(color: AppColors.cameraBackdrop),
        // Marco de escaneo indicativo.
        Center(
          child: Container(
            width: 320,
            height: 160,
            decoration: BoxDecoration(
              border: Border.all(
                color: _scanning ? AppColors.scanActive : AppColors.onDark,
                width: 3,
              ),
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Container(
            color: AppColors.cameraScrim,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _scanning
                      ? 'Leyendo código…'
                      : 'Apunta el código de barras al cuadro',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.onDark,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: _scanning ? null : _scan,
                      icon: const Icon(LucideIcons.scan),
                      label: const Text('Escanear'),
                    ),
                    const SizedBox(width: 12),
                    const Spacer(),
                    const Text(
                      'Automático',
                      style: TextStyle(color: AppColors.onDark),
                    ),
                    Switch(
                      value: _auto,
                      onChanged: (value) {
                        setState(() => _auto = value);
                        if (value) {
                          _startTimer();
                        } else {
                          _timer?.cancel();
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
