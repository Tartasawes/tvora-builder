import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/vod.dart';
import 'storage.dart';

/// A saved movie, episode or series, for Continue Watching and My List.
/// Kept on the device only, per household profile.
class Saved {
  final String kind; // movie, episode, series
  final String id, name, cover, streamUrl, plot, seriesId;
  final double rating;
  final int year;
  const Saved({required this.kind, required this.id, required this.name, required this.cover,
      this.streamUrl = '', this.plot = '', this.seriesId = '', this.rating = 0, this.year = 0});

  factory Saved.movie(VodItem v) => Saved(kind: 'movie', id: v.id, name: v.name, cover: v.cover,
      streamUrl: v.streamUrl, plot: v.plot, rating: v.rating, year: v.year);

  factory Saved.series(SeriesItem s) => Saved(kind: 'series', id: s.id, name: s.name, cover: s.cover,
      plot: s.plot, rating: s.rating, year: s.year);

  VodItem toVod() => VodItem(id: id, name: name, group: '', cover: cover, streamUrl: streamUrl,
      plot: plot, rating: rating, year: year);

  SeriesItem toSeries() => SeriesItem(id: id, name: name, group: '', cover: cover, plot: plot,
      rating: rating, year: year);

  Map<String, dynamic> toJson() => {'kind': kind, 'id': id, 'name': name, 'cover': cover,
      'url': streamUrl, 'plot': plot, 'series': seriesId, 'rating': rating, 'year': year};

  factory Saved.fromJson(Map<String, dynamic> j) => Saved(kind: '${j['kind']}', id: '${j['id']}',
      name: '${j['name']}', cover: '${j['cover']}', streamUrl: '${j['url'] ?? ''}',
      plot: '${j['plot'] ?? ''}', seriesId: '${j['series'] ?? ''}',
      rating: (j['rating'] as num?)?.toDouble() ?? 0, year: (j['year'] as num?)?.toInt() ?? 0);
}

class Library {
  /// Bumped on every change so open screens can reload.
  static final changes = ValueNotifier<int>(0);

  static Future<String> _key(String list) async => '${list}_${await Storage.activeProfileId() ?? ''}';

  static Future<List<Saved>> _read(String list) async {
    final p = await SharedPreferences.getInstance();
    try {
      final raw = jsonDecode(p.getString(await _key(list)) ?? '[]') as List;
      return [for (final j in raw) Saved.fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(String list, List<Saved> items) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(await _key(list), jsonEncode([for (final i in items) i.toJson()]));
    changes.value++;
  }

  static Future<List<Saved>> continueWatching() => _read('continue');

  /// Newest first; one entry per series, so a show doesn't fill the row.
  static Future<void> keepWatching(Saved item) async {
    final list = await _read('continue');
    // Already on top: skip the write, this is called every few seconds.
    if (list.isNotEmpty && list.first.kind == item.kind && list.first.id == item.id) return;
    list.removeWhere((e) => (e.kind == item.kind && e.id == item.id) ||
        (item.seriesId.isNotEmpty && e.seriesId == item.seriesId));
    list.insert(0, item);
    await _write('continue', list.take(20).toList());
  }

  static Future<void> finished(Saved item) async {
    final list = await _read('continue');
    final before = list.length;
    list.removeWhere((e) => e.kind == item.kind && e.id == item.id);
    if (list.length != before) await _write('continue', list);
  }

  static Future<List<Saved>> myList() => _read('mylist');

  static Future<bool> inMyList(Saved item) async =>
      (await _read('mylist')).any((e) => e.kind == item.kind && e.id == item.id);

  /// Adds or removes, and returns whether it is now in the list.
  static Future<bool> toggleMyList(Saved item) async {
    final list = await _read('mylist');
    final before = list.length;
    list.removeWhere((e) => e.kind == item.kind && e.id == item.id);
    final adding = list.length == before;
    if (adding) list.insert(0, item);
    await _write('mylist', list);
    return adding;
  }
}
