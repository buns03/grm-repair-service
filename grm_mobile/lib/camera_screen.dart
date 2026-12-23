import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

/// Full-screen camera. Pops with the photo, or with null when Back is pressed.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _cam;
  String _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final all = await availableCameras();
      if (all.isEmpty) {
        if (mounted) setState(() => _error = 'No camera found on this device.');
        return;
      }
      final back = all.firstWhere((c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => all.first);
      // medium keeps photos small enough to send in chat
      final cam = CameraController(back, ResolutionPreset.medium, enableAudio: false);
      await cam.initialize();
      if (!mounted) {
        await cam.dispose();
        return;
      }
      setState(() => _cam = cam);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.code.startsWith('CameraAccessDenied')
          ? 'Camera permission is off. Allow it in phone Settings.'
          : 'Could not open the camera (${e.code}).');
    }
  }

  Future<void> _capture() async {
    final cam = _cam;
    if (cam == null || _busy) return;
    setState(() => _busy = true);
    try {
      final photo = await cam.takePicture();
      if (mounted) Navigator.pop(context, photo);
    } on CameraException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not take the photo (${e.code}).';
        });
      }
    }
  }

  @override
  void dispose() {
    _cam?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(children: [
          Center(
            child: _error.isNotEmpty
                ? Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(_error,
                        textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                  )
                : _cam == null
                    ? const CircularProgressIndicator()
                    : CameraPreview(_cam!),
          ),
          Positioned(
            top: 8,
            left: 8,
            child: IconButton.filled(
              style: IconButton.styleFrom(
                  backgroundColor: Colors.black54, foregroundColor: Colors.white),
              tooltip: 'Back',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back),
            ),
          ),
          if (_cam != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: IconButton.filled(
                  iconSize: 34,
                  padding: const EdgeInsets.all(18),
                  tooltip: 'Take photo',
                  onPressed: _busy ? null : _capture,
                  icon: const Icon(Icons.camera_alt),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}