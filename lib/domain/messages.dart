import 'dart:math';

import 'milestones.dart';
import 'models.dart';
import 'score.dart';

/// Words for the good moments, picked by what kind of moment it was. Plain text, no emojis.

final _random = Random();
String? _lastTaskLine;

/// The snack after a task is ticked off, never the same line twice in a row.
/// [openLeft]: open tasks still on today's list; [daysOpen]: how long this one waited.
String taskDoneLine(Task t, {required int openLeft, required int daysOpen, required int hour}) {
  final pool = openLeft == 0
      ? const [
          'List clear. Suspicious.',
          'Nothing left. Go outside.',
          'All done. The day is yours now.',
          'Empty list. Look at you.',
        ]
      : !t.repeatDaily && daysOpen >= Task.oldAfterDays
          ? [
              'That one waited $daysOpen days. Gone now.',
              '$daysOpen days on the list, done in one tap.',
              'Finally. $daysOpen days of guilt, cleared.',
              'The old one is gone. Lighter already.',
            ]
          : t.isTop3
              ? const [
                  'A top 3 down. That is the stuff that matters.',
                  'Big one done. Breathe.',
                  'Top 3 thing, handled.',
                  'One of the big three. Nice.',
                ]
              : t.repeatDaily
                  ? const [
                      'Daily one done. Same time tomorrow.',
                      'Routine kept. Boring works.',
                      'Another day of it. That is how it sticks.',
                      'Done again. Showing up is the trick.',
                    ]
                  : hour < 9
                      ? const [
                          'Done before 9. Who are you?',
                          'Early win. The rest of the day is easier now.',
                          'Morning you is on fire.',
                        ]
                      : hour >= 21
                          ? const [
                              'Late, but done. Counts the same.',
                              'Squeezed in before bed. Nice.',
                              'Night shift finish. Now sleep.',
                            ]
                          : [
                              'Done. Look at you.',
                              'One less thing. $openLeft to go.',
                              'Ticked. Next.',
                              'Gone. Your brain says thanks.',
                              'Done, and no reel was harmed.',
                              'Small win. They add up.',
                              'That is how it is done.',
                              'Crossed off. Feels good, right?',
                            ];
  final choices = pool.where((l) => l != _lastTaskLine).toList();
  final line = choices[_random.nextInt(choices.length)];
  _lastTaskLine = line;
  return line;
}

/// What the mascot says on Today for its [mood]; tapping it shows the next line.
List<String> mascotLines(
  MascotMood mood, {
  required int habitsDone,
  required int habitsTotal,
  required int reels,
  required int limit,
}) {
  final habits = habitsTotal > 0 ? '$habitsDone of $habitsTotal habits so far.' : null;
  return switch (mood) {
    MascotMood.sleepy => const [
        'Quiet hours. One small thing is enough.',
        'Sleepy here too. Water first, then one habit.',
        'Rest counts. Phone down soon?',
      ],
    MascotMood.calm => [
        'Nothing on fire. Pick one habit.',
        ?habits,
        '$reels reels so far. Under control.',
        'One task, then a break. Deal?',
      ],
    MascotMood.happy => [
        if (habitsTotal > 0)
          habitsDone >= habitsTotal ? 'All habits done. Top tasks next?' : 'Halfway there: $habitsDone of $habitsTotal habits.',
        'Look at you go.',
        'Keep rolling, brother.',
      ],
    MascotMood.cheering => const [
        'All done. Go live your life.',
        'Everything ticked. Proud of you.',
        'Clean sweep today.',
      ],
    MascotMood.worried => [
        '$reels reels. The limit is $limit. Careful.',
        'Getting close to the limit, brother.',
        'Maybe a walk instead?',
      ],
    MascotMood.ew => [
        '$reels reels. Ew, brother. Ew.',
        'Limit passed. Put it down.',
        'Your thumb needs a holiday.',
      ],
  };
}

/// Title and line for a milestone card.
({String title, String line}) milestoneText(Milestone m) {
  if (!m.streak) {
    return (
      title: m.multi ? '${m.n} full days' : '${m.n} times',
      line: '${m.habit}, done ${m.n} ${m.multi ? 'full days' : 'times'} since you started.',
    );
  }
  final why = switch (m.n) {
    7 => 'A full week. It is becoming yours.',
    21 => 'Three weeks. This is a habit now.',
    30 => 'A whole month. Respect.',
    50 => 'Fifty days. Quietly impressive.',
    100 => 'A hundred days. Legend stuff.',
    200 => 'Two hundred days. Unstoppable.',
    _ => 'A full year. Take a bow.',
  };
  return (title: '${m.n} days in a row', line: '${m.habit}. $why');
}

/// The once-a-day moment when every habit due today is done.
({String title, String line}) dayCompleteText(int habits) => (
      title: 'All habits done today',
      line: habits == 1 ? 'The one that mattered, done. The rest of the day is yours.' : 'That is $habits of $habits. The rest of the day is yours.',
    );
