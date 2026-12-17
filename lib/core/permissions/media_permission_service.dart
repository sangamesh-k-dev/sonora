import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:permission_handler/permission_handler.dart';

class MediaPermissionService {
  MediaPermissionService({OnAudioQuery? audioQuery})
    : _audioQuery = audioQuery ?? OnAudioQuery();

  final OnAudioQuery _audioQuery;

  Future<bool> hasPermission() async {
    if (kIsWeb) return true;
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        final queryGranted = await _audioQuery.permissionsStatus();
        if (queryGranted) return true;
        if (Platform.isAndroid) {
          final audioStatus = await Permission.audio.status;
          final storageStatus = await Permission.storage.status;
          return audioStatus.isGranted || storageStatus.isGranted;
        }
        if (Platform.isIOS) {
          final mediaStatus = await Permission.mediaLibrary.status;
          return mediaStatus.isGranted;
        }
      }
    } catch (e) {
      debugPrint('Permission status check failed: $e');
    }
    return false;
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return true;
    try {
      if (Platform.isAndroid) {
        final audioStatus = await Permission.audio.request();
        if (audioStatus.isGranted) return true;
        final storageStatus = await Permission.storage.request();
        if (storageStatus.isGranted) return true;
      } else if (Platform.isIOS) {
        final mediaStatus = await Permission.mediaLibrary.request();
        if (mediaStatus.isGranted) return true;
      }
      return await _audioQuery.checkAndRequest(retryRequest: true);
    } catch (e) {
      debugPrint('Permission request failed: $e');
      return false;
    }
  }

  Future<void> openSystemSettings() => openAppSettings();
}
