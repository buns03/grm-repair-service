import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'repair_detail.dart';
import 'sounds.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class PushService {
  static final _local = FlutterLocalNotificationsPlugin();
  static bool homeReady = false; // true while the main screen is showing
  static String? _pending;
  static int _id = 100;

  // heads-up with the phone's notification sound (used when the app is not on screen)
  static const _loud = AndroidNotificationChannel(
    'grm_alerts',
    'GRM alerts',
    description: 'New repairs, chats and taken tasks',
    importance: Importance.high,
  );
  // heads-up banner, silent (used while the app is on screen; our own sounds play)
  static const _quiet = AndroidNotificationChannel(
    'grm_alerts_quiet',
    'GRM alerts (app open)',
    description: 'Pop-up banners while the app is open',
    importance: Importance.high,
    playSound: false,
  );
  static const _service = AndroidNotificationChannel(
    'grm_service',
    'GRM background service',
    description: 'Keeps alerts running',
    importance: Importance.low,
  );

  static AndroidFlutterLocalNotificationsPlugin? get _android => _local
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  static Future<void> init() async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (r) => _open(r.payload),
    );
    final a = _android;
    await a?.createNotificationChannel(_loud);
    await a?.createNotificationChannel(_quiet);
    await a?.createNotificationChannel(_service);

    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _open(launch!.notificationResponse?.payload);
    }
  }

  // called when the main screen appears (after login)
  static Future<void> start() async {
    try {
      await _android?.requestNotificationsPermission();
      if (Sounds.bg) await startService();
    } catch (e) {
      debugPrint('push start: $e');
    }
  }

  static Future<void> startService() async {
    try {
      await _android?.startForegroundService(
        id: 1,
        title: 'GRM Repair',
        body: 'Alerts are on: new repairs, chats and taken tasks.',
        notificationDetails: const AndroidNotificationDetails(
          'grm_service',
          'GRM background service',
          channelDescription: 'Keeps alerts running',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          playSound: false,
          showWhen: false,
        ),
        startType: AndroidServiceStartType.startSticky,
        foregroundServiceTypes: {
          AndroidServiceForegroundType.foregroundServiceTypeSpecialUse,
        },
      );
    } catch (e) {
      debugPrint('foreground service: $e');
    }
  }

  static Future<void> stopService() async {
    try {
      await _android?.stopForegroundService();
    } catch (_) {}
  }

  static Future<void> setBackground(bool on) async {
    Sounds.bg = on;
    await Sounds.save();
    if (on) {
      await startService();
    } else {
      await stopService();
    }
  }

  // sound: 'chat' or 'taken' (our own sounds, used while the app is on screen)
  static Future<void> alert({
    required String title,
    required String body,
    required String sound,
    String? repairId,
  }) async {
    final onScreen =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    final quiet = onScreen || !Sounds.on;
    if (onScreen) Sounds.play(sound);
    final ch = quiet ? _quiet : _loud;
    await _local.show(
      id: _id++,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          ch.id,
          ch.name,
          channelDescription: ch.description,
          importance: Importance.high,
          priority: Priority.high,
          playSound: !quiet,
          styleInformation: BigTextStyleInformation(body),
        ),
      ),
      payload: repairId,
    );
  }

  static void _open(String? repairId) {
    if (repairId == null || repairId.isEmpty) return;
    _pending = repairId;
    openPending();
  }

  // opens the tapped repair once the main screen is ready
  static void openPending() {
    final id = _pending;
    if (id == null || !homeReady) return;
    _pending = null;
    navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => RepairDetailScreen(repairId: id)),
    );
  }
}
