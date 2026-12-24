import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../domain/library.dart';
import '../../../core/theme.dart';
import '../scene_tools.dart';
import 'book_art.dart';
import 'book_view.dart';
import 'library_view_model.dart';
import 'room_scene.dart';
import 'treats_screen.dart';

const _wall = Color(0xFF180E12);

/// Inside the library of the focus scene: its rooms (swipe; new ones open with more books), then
/// every book on shelves, a week each.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: LibraryViewModel.of,
        child: const NightTheme(child: _LibraryView()),
      );
}

class _LibraryView extends StatefulWidget {
  const _LibraryView();

  @override
  State<_LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<_LibraryView> {
  PageController? _pages;
  int _page = 0;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<LibraryViewModel>();
    if (!vm.loaded) return const Scaffold(backgroundColor: _wall);
    final size = MediaQuery.sizeOf(context);
    final count = vm.finished.length;
    if (_pages == null) {
      _page = LibraryRoom.current(count).index;
      _pages = PageController(initialPage: _page);
    }
    final room = LibraryRoom.values[_page];
    final shelves = [
      for (final w in vm.weeks)
        for (final (i, row) in _packed(w.books, size.width).indexed.toList().reversed)
          (week: w, books: row, last: i == 0),
    ];
    return Scaffold(
      backgroundColor: _wall,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: math.min(size.width * 0.97, math.max(size.height * 0.5, 260)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    controller: _pages,
                    itemCount: LibraryRoom.values.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) {
                      final r = LibraryRoom.values[i];
                      return RoomScene(
                        room: r,
                        open: r.isOpen(count),
                        books: r.shelf(vm.finished),
                        readers: r.readers(count),
                      );
                    },
                  ),
                  const Align(
                    alignment: Alignment.bottomCenter,
                    child: IgnorePointer(
                      child: SizedBox(
                        height: 80,
                        width: double.infinity,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x00180E12), _wall],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(6, 4, 12, 0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              tooltip: 'Back',
                              icon: const Icon(Icons.arrow_back_rounded),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            OutlinedButton.icon(
                              style: onDark.copyWith(
                                minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
                                backgroundColor: const WidgetStatePropertyAll(Color(0x99130E22)),
                              ),
                              icon: const Icon(Icons.storefront_rounded, size: 19),
                              label: Text('${vm.points} points'),
                              onPressed: () => Navigator.of(context)
                                  .push(MaterialPageRoute<void>(builder: (_) => const TreatsScreen())),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(room.title, style: ewText(30, 800, width: 80, color: EwColors.dark.text, height: 1.1)),
                  const SizedBox(height: 4),
                  Text(room.line(count), style: ewText(15, 500, color: const Color(0xFFD9C6B8))),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      for (final r in LibraryRoom.values)
                        Container(
                          margin: const EdgeInsets.only(right: 7),
                          width: r == room ? 20 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: r == room
                                ? EwColors.dark.warn
                                : r.isOpen(count)
                                    ? const Color(0xFF8A6A52)
                                    : const Color(0xFF3D2A28),
                          ),
                        ),
                      if (vm.bookCount > 0)
                        Expanded(
                          child: Text(
                            '${_books(vm.bookCount)}, ${vm.pages} pages in all',
                            textAlign: TextAlign.end,
                            style: ewText(13.5, 500, color: const Color(0xFFB59F92)),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (shelves.isEmpty)
            SliverToBoxAdapter(child: _Empty(onStart: () => Navigator.of(context).pop()))
          else
            SliverList.builder(
              itemCount: shelves.length,
              itemBuilder: (_, i) {
                final s = shelves[i];
                return _Shelf(books: s.books, week: s.last ? s.week : null);
              },
            ),
          SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 24)),
        ],
      ),
    );
  }
}

String _books(int n) => n == 1 ? '1 book' : '$n books';

const _shelfHeight = 128.0;
const _spineHeight = 114.0;

/// A book's room on the shelf: a leaning one needs a little more.
double _place(Book b, bool first) =>
    spineWidth(b, _spineHeight) + (BookLook(b.id).leans && !first ? _spineHeight * 0.13 + 3 : 1.2);

/// Books in rows that fit [width], in order.
List<List<Book>> _packed(List<Book> books, double width) {
  final rows = <List<Book>>[[]];
  var x = 0.0;
  for (final b in books) {
    if (rows.last.isNotEmpty && x + _place(b, false) > width - 32) {
      rows.add([]);
      x = 0;
    }
    x += _place(b, rows.last.isEmpty);
    rows.last.add(b);
  }
  return rows;
}

/// One board with books on it. The board under a week's first books carries its brass label.
class _Shelf extends StatelessWidget {
  const _Shelf({required this.books, required this.week});

  final List<Book> books;
  final BookWeek? week;

  @override
  Widget build(BuildContext context) {
    final w = week;
    return Column(
      children: [
        Container(
          height: _shelfHeight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF120A0D), Color(0xFF241512), Color(0xFF33201A)],
              stops: [0, 0.35, 1],
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, b) in books.indexed) _Spine(book: b, first: i == 0),
            ],
          ),
        ),
        CustomPaint(
          painter: const _BoardPainter(),
          child: w == null
              ? const SizedBox(height: 14, width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(11, 2, 11, 3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFFF3D38A), Color(0xFFC99A42), Color(0xFF9A6C24)],
                          ),
                        ),
                        child: Text(w.label, style: ewText(13, 640, color: const Color(0xFF2A150D))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${_books(w.books.length)}, ${w.pages} pages',
                          textAlign: TextAlign.end,
                          style: ewText(12.5, 520, color: const Color(0xFFF0DBBB)),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _BoardPainter extends CustomPainter {
  const _BoardPainter();

  @override
  void paint(Canvas canvas, Size size) => paintPlank(canvas, Offset.zero & size, const Color(0xFF6B3A1E));

  @override
  bool shouldRepaint(_BoardPainter old) => false;
}

class _Spine extends StatelessWidget {
  const _Spine({required this.book, required this.first});

  final Book book;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final width = spineWidth(book, _spineHeight);
    final leans = BookLook(book.id).leans && !first;
    final spine = CustomPaint(size: Size(width, _spineHeight), painter: SpinePainter(book));
    return Semantics(
      button: true,
      label: '${book.name}, ${book.pages} pages${book.finished ? '' : ', unfinished'}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openBook(context, book),
        child: SizedBox(
          width: _place(book, first),
          height: _shelfHeight,
          child: Align(
            alignment: Alignment.bottomRight,
            // Leaning on the book to its left.
            child: leans
                ? Transform.rotate(angle: -0.13, alignment: Alignment.bottomRight, child: spine)
                : Padding(padding: const EdgeInsets.only(right: 1.2), child: spine),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          const _Shelf(books: [], week: null),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Every focus session writes a book, one page a minute. The first one goes on this shelf.',
                  style: ewText(16, 480, color: EwColors.dark.text, height: 1.35),
                ),
                const SizedBox(height: 18),
                FilledButton(onPressed: onStart, child: const Text('Write the first book')),
              ],
            ),
          ),
        ],
      );
}
