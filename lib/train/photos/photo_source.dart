import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// The Swift sides are ios/Runner/CoachPhotosChannel.swift and
// macos/Runner/CoachPhotosChannel.swift, with one encoder between them
// (ios/Runner/CoachPhotoEncoder.swift): an upright JPEG with no metadata.
// Bytes cross the channel; nothing is written to disk on either side, and no
// failure carries any of it.

/// The contract's bounds on one photo (docs/fitness/coach-food-photos.md).
const int maxPickedPhotoBytes = 520000;
const int maxPickedPhotoEdge = 2000;

/// A photo as the platform re-encoded it, not yet sent or stored.
@immutable
class PickedPhoto {
  const PickedPhoto({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

enum PhotoPickStatus {
  picked,
  cancelled,
  noCamera,

  /// The person has refused the camera to Penchant.
  denied,
  failed,
}

@immutable
class PhotoPick {
  const PhotoPick(
    this.status, {
    this.photos = const <PickedPhoto>[],
    this.unread = 0,
  });

  final PhotoPickStatus status;

  /// In the order chosen.
  final List<PickedPhoto> photos;

  /// How many chosen could not be read as photos.
  final int unread;
}

abstract interface class PhotoSource {
  bool get hasCamera;

  /// Whether a paste or a drop can carry a photo (the Mac).
  bool get takesDrops;

  Future<PhotoPick> camera();

  /// At most [limit], in the order chosen: the photo library on iPhone, the
  /// open panel on the Mac.
  Future<PhotoPick> choose({required int limit});

  /// The photos on the clipboard, or cancelled when it holds none.
  Future<PhotoPick> paste({required int limit});

  /// Lets a drop on the window add up to [limit] photos, 0 for none.
  Future<void> allowDrops(int limit);

  Stream<PhotoPick> get dropped;

  /// The system share sheet, from [from] where it is a popover.
  Future<bool> share(Uint8List jpeg, Rect from);
}

/// No call throws.
class ChannelPhotoSource implements PhotoSource {
  ChannelPhotoSource({required bool mac, MethodChannel? channel})
    : hasCamera = !mac,
      takesDrops = mac,
      _channel =
          channel ??
          const MethodChannel('com.screendead.penchant/coach_photos') {
    if (mac) {
      _channel.setMethodCallHandler((MethodCall call) async {
        if (call.method == 'dropped') _drops.add(readPick(call.arguments));
      });
    }
  }

  final MethodChannel _channel;
  final StreamController<PhotoPick> _drops =
      StreamController<PhotoPick>.broadcast();

  @override
  final bool hasCamera;

  @override
  final bool takesDrops;

  @override
  Stream<PhotoPick> get dropped => _drops.stream;

  @override
  Future<PhotoPick> camera() => _pick('camera', 1);

  @override
  Future<PhotoPick> choose({required int limit}) => _pick('library', limit);

  @override
  Future<PhotoPick> paste({required int limit}) => _pick('paste', limit);

  Future<PhotoPick> _pick(String method, int limit) async {
    try {
      return readPick(
        await _channel.invokeMethod<Object?>(method, <String, Object?>{
          'limit': limit,
        }),
      );
    } on Object {
      return const PhotoPick(PhotoPickStatus.failed);
    }
  }

  @override
  Future<void> allowDrops(int limit) async {
    if (!takesDrops) return;
    try {
      await _channel.invokeMethod<void>('drops', <String, Object?>{
        'limit': limit,
      });
    } on Object {
      // Without drops the button still attaches.
    }
  }

  @override
  Future<bool> share(Uint8List jpeg, Rect from) async {
    try {
      return await _channel.invokeMethod<bool>('share', <String, Object?>{
            'bytes': jpeg,
            'x': from.left,
            'y': from.top,
            'width': from.width,
            'height': from.height,
          }) ??
          false;
    } on Object {
      return false;
    }
  }

  /// Reads the platform's answer. A photo outside the contract is counted as
  /// unread, since the server and the rules would refuse it.
  @visibleForTesting
  static PhotoPick readPick(Object? answer) {
    if (answer is! Map<Object?, Object?>) {
      return const PhotoPick(PhotoPickStatus.failed);
    }
    final PhotoPickStatus status = PhotoPickStatus.values.firstWhere(
      (PhotoPickStatus s) => s.name == answer['status'],
      orElse: () => PhotoPickStatus.failed,
    );
    if (status != PhotoPickStatus.picked) return PhotoPick(status);
    final Object? raw = answer['photos'];
    final List<PickedPhoto> photos = <PickedPhoto>[];
    int unread = answer['unread'] is int ? answer['unread']! as int : 0;
    for (final Object? p in raw is List<Object?> ? raw : const <Object?>[]) {
      final PickedPhoto? photo = _photo(p);
      photo == null ? unread++ : photos.add(photo);
    }
    return PhotoPick(
      photos.isEmpty ? PhotoPickStatus.failed : PhotoPickStatus.picked,
      photos: photos,
      unread: unread,
    );
  }

  static PickedPhoto? _photo(Object? p) {
    if (p
        case {
          'bytes': final Uint8List bytes,
          'width': final int width,
          'height': final int height,
        }
        when width > 0 &&
            height > 0 &&
            width <= maxPickedPhotoEdge &&
            height <= maxPickedPhotoEdge &&
            bytes.length > 3 &&
            bytes.length <= maxPickedPhotoBytes &&
            bytes[0] == 0xFF &&
            bytes[1] == 0xD8 &&
            bytes[2] == 0xFF) {
      return PickedPhoto(bytes: bytes, width: width, height: height);
    }
    return null;
  }
}

/// Null where there is no picker, which hides the attach button.
final photoSourceProvider = Provider<PhotoSource?>(
  (Ref ref) => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => ChannelPhotoSource(mac: false),
    TargetPlatform.macOS => ChannelPhotoSource(mac: true),
    _ => null,
  },
);
