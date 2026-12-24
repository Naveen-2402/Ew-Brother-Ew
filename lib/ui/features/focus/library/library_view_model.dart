import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../data/focus_repository.dart';
import '../../../../data/treats_repository.dart';
import '../../../../domain/library.dart';
import '../../../app_controller.dart';

/// The library (every session a book) and the treats its points pay for.
class LibraryViewModel extends ChangeNotifier {
  LibraryViewModel({required this.app, required this.focus, required this.treatsRepo}) {
    app.signal.addListener(load);
    load();
  }

  factory LibraryViewModel.of(BuildContext c) => LibraryViewModel(
        app: c.read<AppController>(),
        focus: c.read<FocusRepository>(),
        treatsRepo: c.read<TreatsRepository>(),
      );

  final AppController app;
  final FocusRepository focus;
  final TreatsRepository treatsRepo;

  /// Finished books, oldest first: they stand in the rooms.
  List<Book> finished = const [];
  List<BookWeek> weeks = const [];

  /// Books and pages in all, unfinished ones too.
  int bookCount = 0;
  int pages = 0;

  int points = 0;
  List<Treat> treats = const [];
  List<TakenTreat> taken = const [];
  bool loaded = false;

  int _generation = 0;
  bool _disposed = false;

  Future<void> load() async {
    if (!app.database.isOpen) return;
    final gen = ++_generation;
    try {
      final books = await focus.books();
      final p = await treatsRepo.points(app.settings.celebratedMilestones?.length ?? 0);
      final t = await treatsRepo.treats();
      final log = await treatsRepo.taken();
      if (gen != _generation || _disposed) return;
      finished = [for (final b in books) if (b.finished) b];
      weeks = bookWeeks(books, app.today, app.settings.dayResetHour);
      bookCount = books.length;
      pages = books.fold(0, (s, b) => s + b.pages);
      points = p;
      treats = t;
      taken = log;
      loaded = true;
    } catch (_) {
      return; // database closed for a restore: the next signal loads again
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    app.signal.removeListener(load);
    super.dispose();
  }
}
