import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'camera_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'util.dart';

const _maxChars = 700000; // a Firestore document can't exceed 1 MB

class ChatImage {
  final String url;
  final Uint8List bytes;
  ChatImage(this.url, this.bytes);
}

/// Returns null if the user cancels. Throws AppError with the reason.
Future<ChatImage?> pickChatImage(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('Take a photo'),
          onTap: () => Navigator.pop(ctx, ImageSource.camera),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Choose from gallery'),
          onTap: () => Navigator.pop(ctx, ImageSource.gallery),
        ),
      ]),
    ),
  );
  if (source == null) return null;

  try {
    if (!context.mounted) return null;
    final f = source == ImageSource.camera
        ? await Navigator.push<XFile>(
            context, MaterialPageRoute(builder: (_) => const CameraScreen()))
        : await ImagePicker().pickImage(
            source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 60);
    if (f == null) return null;
    final bytes = await f.readAsBytes();
    if (bytes.isEmpty) throw AppError('That image file is empty or damaged.');
    final png = f.path.toLowerCase().endsWith('.png');
    final url = 'data:image/${png ? 'png' : 'jpeg'};base64,${base64Encode(bytes)}';
    if (url.length > _maxChars) {
      final kb = (bytes.length / 1024).round();
      throw AppError('Image too large ($kb KB, limit about 500 KB).'
          '${png ? ' Crop the screenshot or take a photo instead.' : ''}');
    }
    return ChatImage(url, bytes);
  } on PlatformException catch (e) {
    if (e.code == 'camera_access_denied') {
      throw AppError('Camera permission is off. Allow it in phone Settings.');
    }
    if (e.code == 'photo_access_denied') {
      throw AppError('Photo permission is off. Allow it in phone Settings.');
    }
    if (e.code == 'no_available_camera') {
      throw AppError('No camera found on this device.');
    }
    throw AppError('Could not open the image (${e.code}).');
  }
}

/// Short reason why a message failed to send.
String sendReason(Object e) {
  if (e is FirebaseException) {
    switch (e.code) {
      case 'permission-denied':
        return 'Not sent: blocked by the database rules.';
      case 'invalid-argument':
        return 'Not sent: the image is too large.';
      case 'resource-exhausted':
        return 'Not sent: daily database limit reached.';
      case 'unavailable':
        return 'Not sent: no internet connection.';
      case 'unauthenticated':
        return 'Not sent: please sign in again.';
      default:
        return 'Not sent: ${e.message ?? e.code}';
    }
  }
  return 'Not sent: $e';
}