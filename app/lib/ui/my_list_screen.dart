import 'package:flutter/material.dart';
import '../services/library.dart';
import 'movie_detail_screen.dart';
import 'section_rail.dart';
import 'series_detail_screen.dart';
import 'tv_widgets.dart';

class MyListScreen extends StatefulWidget {
  const MyListScreen({super.key});
  @override
  State<MyListScreen> createState() => _MyListScreenState();
}

class _MyListScreenState extends State<MyListScreen> {
  final _railFocus = FocusNode();
  List<Saved>? items;

  @override
  void initState() {
    super.initState();
    Library.changes.addListener(_load);
    _load();
  }

  Future<void> _load() async {
    final list = await Library.myList();
    if (mounted) setState(() => items = list);
  }

  @override
  void dispose() {
    Library.changes.removeListener(_load);
    _railFocus.dispose();
    super.dispose();
  }

  void _open(Saved s) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => s.kind == 'series'
        ? SeriesDetailScreen(series: s.toSeries())
        : MovieDetailScreen(item: s.toVod())));
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    return Scaffold(
      appBar: AppBar(title: const Text('My List')),
      body: Row(children: [
        SectionRail(current: AppSection.myList, railFocus: _railFocus),
        const VerticalDivider(width: 1),
        Expanded(
          child: list == null
              ? const Center(child: CircularProgressIndicator())
              : list.isEmpty
                  ? const Center(child: Text('Nothing saved yet. Open a movie or show and choose "Add to My List".'))
                  : GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 6, mainAxisSpacing: 16, crossAxisSpacing: 16, childAspectRatio: 0.62),
                      itemCount: list.length,
                      itemBuilder: (_, i) => PosterTile(
                          title: list[i].name, cover: list[i].cover, autofocus: i == 0, onSelect: () => _open(list[i])),
                    ),
        ),
      ]),
    );
  }
}
