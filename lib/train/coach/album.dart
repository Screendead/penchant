// The photos the person has sent their coach, as `coachState.album` lists
// them (docs/fitness/coach-food-photos.md, "Photos"). The images are in
// `coachPhotos` (lib/train/photos/photo_store.dart).

import 'dart:convert';

import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/food/food.dart' show photoIdPattern;

const int maxAlbum = 300;

/// The most the album may take of the coach state: past it the oldest go,
/// whatever their number.
const int maxAlbumBytes = 40 * 1024;
const int maxPhotoNote = 120;

enum PhotoKind { label, meal, kit, body, other }

class AlbumPhoto {
  const AlbumPhoto({
    required this.id,
    required this.doc,
    required this.at,
    this.kind,
    this.note,
  });

  /// `f<n>`, never reused: the only id the coach sees.
  final String id;

  /// Its `coachPhotos` document.
  final String doc;
  final DateTime at;
  final PhotoKind? kind;

  /// What it shows, in the coach's words.
  final String? note;

  AlbumPhoto noted(PhotoKind kind, String note) =>
      AlbumPhoto(id: id, doc: doc, at: at, kind: kind, note: note);

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'doc': doc,
    'at': instantOut(at),
    'kind': ?kind?.name,
    'note': ?note,
  };

  static AlbumPhoto? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final String? doc = textIn(m['doc'], 128);
    final DateTime? at = instantIn(m['at']);
    if (id is! String || !photoIdPattern.hasMatch(id)) return null;
    if (doc == null || at == null) return null;
    return AlbumPhoto(
      id: id,
      doc: doc,
      at: at,
      kind: byName(PhotoKind.values, m['kind']),
      note: textIn(m['note'], maxPhotoNote),
    );
  }
}

/// [album], oldest first, within its limits: the oldest are dropped.
List<AlbumPhoto> fittingAlbum(List<AlbumPhoto> album) {
  int room = maxAlbumBytes;
  int from = album.length;
  while (from > 0 && album.length - from < maxAlbum) {
    room -= utf8.encode(jsonEncode(album[from - 1].toJson())).length + 1;
    if (room < 0) break;
    from--;
  }
  return from == 0 ? album : album.sublist(from);
}
