import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// The Swift side is ios/Runner/HouseholdScanChannel.swift: a camera view
// with a frame that reads one QR code on the device and returns its text.
// Nothing is recorded or kept. The text is a household code, a secret: it
// never goes into an error report or a log.

enum QrScanStatus {
  scanned,
  cancelled,

  /// The person tapped "Type the code instead" under the camera.
  typeInstead,
  noCamera,

  /// The person has refused the camera to Penchant.
  denied,
  failed,
}

@immutable
class QrScan {
  const QrScan(this.status, {this.text});

  final QrScanStatus status;
  final String? text;
}

abstract interface class QrScanner {
  /// Only the iPhone scans; the Mac types the code.
  bool get available;

  Future<QrScan> scan();
}

class ChannelQrScanner implements QrScanner {
  const ChannelQrScanner();

  static const MethodChannel _channel = MethodChannel(
    'com.screendead.penchant/household_scan',
  );

  @override
  bool get available => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<QrScan> scan() async {
    if (!available) return const QrScan(QrScanStatus.noCamera);
    final Map<Object?, Object?>? answer;
    try {
      answer = await _channel.invokeMapMethod<Object?, Object?>('scan');
    } on PlatformException {
      return const QrScan(QrScanStatus.failed);
    } on MissingPluginException {
      return const QrScan(QrScanStatus.noCamera);
    }
    final Object? status = answer?['status'];
    final Object? text = answer?['text'];
    return switch (status) {
      'scanned' when text is String => QrScan(QrScanStatus.scanned, text: text),
      'cancelled' => const QrScan(QrScanStatus.cancelled),
      'typeInstead' => const QrScan(QrScanStatus.typeInstead),
      'noCamera' => const QrScan(QrScanStatus.noCamera),
      'denied' => const QrScan(QrScanStatus.denied),
      _ => const QrScan(QrScanStatus.failed),
    };
  }
}

final Provider<QrScanner> qrScannerProvider = Provider<QrScanner>(
  (Ref ref) => const ChannelQrScanner(),
);
