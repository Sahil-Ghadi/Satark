import 'package:flutter/services.dart';

class DeviceSms {
  final String sender;
  final String body;
  final DateTime timestamp;

  DeviceSms({
    required this.sender,
    required this.body,
    required this.timestamp,
  });

  factory DeviceSms.fromMap(Map<dynamic, dynamic> map) {
    final rawTime = map['timestamp'];
    final time = rawTime is int
        ? DateTime.fromMillisecondsSinceEpoch(rawTime)
        : DateTime.now();

    return DeviceSms(
      sender: (map['sender'] as String?)?.trim() ?? 'Unknown',
      body: (map['body'] as String?)?.trim() ?? '',
      timestamp: time,
    );
  }
}

class SmsService {
  static const _channel = MethodChannel('com.phishguard.phishguard/sms');

  static Function(DeviceSms)? onSmsReceived;
  static Function(String)? onSharedTextReceived;

  static final List<void Function(DeviceSms)> _smsListeners = [];
  static final List<void Function(String)> _sharedTextListeners = [];

  static void addSmsListener(void Function(DeviceSms) listener) {
    if (!_smsListeners.contains(listener)) {
      _smsListeners.add(listener);
    }
  }

  static void removeSmsListener(void Function(DeviceSms) listener) {
    _smsListeners.remove(listener);
  }

  static void addSharedTextListener(void Function(String) listener) {
    if (!_sharedTextListeners.contains(listener)) {
      _sharedTextListeners.add(listener);
    }
  }

  static void removeSharedTextListener(void Function(String) listener) {
    _sharedTextListeners.remove(listener);
  }

  static void initialize() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSmsReceived') {
        final data = call.arguments as Map<dynamic, dynamic>?;
        if (data != null) {
          final sms = DeviceSms.fromMap(data);
          if (onSmsReceived != null) {
            onSmsReceived!(sms);
          }
          for (final listener in List.from(_smsListeners)) {
            listener(sms);
          }
        }
      } else if (call.method == 'onSharedTextReceived') {
        final text = call.arguments as String?;
        if (text != null) {
          if (onSharedTextReceived != null) {
            onSharedTextReceived!(text);
          }
          for (final listener in List.from(_sharedTextListeners)) {
            listener(text);
          }
        }
      }
    });
  }

  static Future<bool> hasPermissions() async {
    try {
      final res = await _channel.invokeMethod<bool>('hasSmsPermissions');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestPermissions() async {
    try {
      final res = await _channel.invokeMethod<bool>('requestSmsPermissions');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<DeviceSms>> getInboxMessages({int limit = 30}) async {
    try {
      final rawList = await _channel.invokeListMethod<dynamic>(
        'getInboxMessages',
        {'limit': limit},
      );
      if (rawList == null) return [];
      return rawList
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => DeviceSms.fromMap(m))
          .where((sms) => sms.body.isNotEmpty)
          .toList();
    } catch (e) {
      return [];
    }
  }

  static Future<bool> hasSendPermission() async {
    try {
      final res = await _channel.invokeMethod<bool>('hasSendSmsPermission');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestSendPermission() async {
    try {
      final res = await _channel.invokeMethod<bool>('requestSendSmsPermission');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> sendDirectSms({
    required String recipient,
    required String message,
  }) async {
    try {
      final res = await _channel.invokeMethod<bool>('sendSms', {
        'phone': recipient.trim(),
        'message': message.trim(),
      });
      return res ?? false;
    } catch (e) {
      return false;
    }
  }

  static Future<String?> getInitialSharedText() async {
    try {
      return await _channel.invokeMethod<String>('getInitialSharedText');
    } catch (_) {
      return null;
    }
  }
}
