import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/logical_day.dart';
import '../../../core/native_bridge.dart';
import '../../../data/repositories.dart';
import '../../app_controller.dart';
import '../../features/focus/scene_tools.dart';
import '../theme.dart';
import 'common.dart';

/// Shared by the pages Last time and Letters and their doors on Today.

/// Second words on a drawn night page.
const pageLavender = Color(0xFFD8D0E8);

/// Shows what [load] finds and loads again after every change of the data. null until it is there.
class FromData<T> extends StatefulWidget {
  const FromData({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T? data) builder;

  @override
  State<FromData<T>> createState() => _FromDataState<T>();
}

class _FromDataState<T> extends State<FromData<T>> {
  late final DataSignal _signal = context.read<DataSignal>();
  T? _data;
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    _signal.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _signal.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final turn = ++_turn;
    try {
      final data = await widget.load();
      if (mounted && turn == _turn) setState(() => _data = data);
    } catch (_) {
      // The database is closed for a restore; the next signal loads again.
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _data);
}

/// The top of a drawn page: back, its name, a line under it and at most one button.
class PageHead extends StatelessWidget {
  const PageHead({super.key, required this.title, this.line, this.button, this.onButton});

  final String title;
  final String? line;
  final String? button;
  final VoidCallback? onButton;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 12, 0),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Back',
              color: EwColors.dark.text,
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: skyText(24, 720, height: 1.15)),
                  if (line case final text?)
                    Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: skyText(13, 520, height: 1.3)),
                ],
              ),
            ),
            if (button case final text?)
              TextButton(
                style: TextButton.styleFrom(
                  backgroundColor: const Color(0x99130E22),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                onPressed: onButton,
                child: Text(text),
              ),
          ],
        ),
      );
}

/// Dark glass under words on a drawn page.
class PageCard extends StatelessWidget {
  const PageCard({super.key, required this.child, this.padding = const EdgeInsets.all(18)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: const Color(0xDB14122C),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0x1AFFFFFF)),
        ),
        child: child,
      );
}

/// Something is to be shown later: ask for notifications when they are off.
Future<void> needNotifications(BuildContext context) async {
  final app = context.read<AppController>();
  final bridge = context.read<NativeBridge>();
  await app.refreshPermissions();
  if (app.permissions.notifications) return;
  await bridge.requestNotifications();
  if (context.mounted) showSnack(context, 'Allow notifications, or it cannot tell you.');
}

/// A date picker on day keys. null when closed without a choice.
Future<String?> pickDay(
  BuildContext context, {
  required String first,
  required String last,
  required String at,
  required String help,
}) async {
  final day = await showDatePicker(
    context: context,
    initialDate: LogicalDay.parse(at),
    firstDate: LogicalDay.parse(first),
    lastDate: LogicalDay.parse(last),
    helpText: help,
  );
  return day == null ? null : LogicalDay.format(day);
}
