import 'dart:math';

/// Pure logic for the Play tab. No Flutter imports, so it's unit-tested in test/games_test.dart.

// ============================================================================ math sprint

class SprintQuestion {
  const SprintQuestion(this.text, this.answer);

  /// e.g. "12 × 7"
  final String text;
  final int answer;
}

/// Mental-arithmetic questions that get harder as [level] rises (the level's starting step plus
/// correct answers so far, see [SprintLevels]). Every answer is a whole number from 0 to 9999,
/// so it can be typed on the keypad.
class SprintGenerator {
  SprintGenerator([Random? random]) : _r = random ?? Random();

  final Random _r;

  int _between(int lo, int hi) => lo + _r.nextInt(hi - lo + 1);

  SprintQuestion next(int level) {
    // Steps 0-4: + and - with small numbers; 5-9: add ×; 10+: add ÷ and bigger numbers;
    // 20+: three-digit sums and bigger tables; 35+: bigger still.
    final ops = level < 5 ? ['+', '-'] : (level < 10 ? ['+', '-', '×'] : ['+', '-', '×', '÷']);
    final op = ops[_r.nextInt(ops.length)];
    final big = level >= 10;
    final huge = level >= 20;
    final top = level >= 35;
    switch (op) {
      case '+':
        final a = huge ? _between(100, top ? 999 : 499) : (big ? _between(20, 99) : _between(2, 20 + level * 4));
        final b = huge ? _between(100, top ? 999 : 499) : (big ? _between(20, 99) : _between(2, 20 + level * 4));
        return SprintQuestion('$a + $b', a + b);
      case '-':
        final a = huge ? _between(150, top ? 999 : 500) : (big ? _between(40, 150) : _between(5, 25 + level * 4));
        final b = _between(huge ? 20 : 1, a); // never negative
        return SprintQuestion('$a − $b', a - b);
      case '×':
        final a = _between(huge ? 6 : 2, top ? 25 : (huge ? 19 : (big ? 15 : 9)));
        final b = _between(huge ? 6 : 2, top ? 19 : (big ? 15 : 12));
        return SprintQuestion('$a × $b', a * b);
      default: // ÷ : built from a product, so it always divides exactly
        final b = _between(huge ? 3 : 2, top ? 19 : (huge ? 15 : 12));
        final q = _between(huge ? 6 : 2, top ? 25 : (huge ? 15 : 12));
        return SprintQuestion('${b * q} ÷ $b', q);
    }
  }
}

/// Math Sprint levels: level N starts the questions N - 1 steps in (up to 40) and needs a
/// higher score to pass (up to 14); 4 and 8 more give 2 and 3 stars. Endless: from level 41
/// every level is as hard as the last, with its own questions.
abstract final class SprintLevels {
  static const seconds = 60;

  static int start(int level) => min(level - 1, 40);

  static int target(int level) => 8 + min(level, 24) ~/ 4;

  /// 0 = not passed.
  static int stars(int level, int score) {
    final t = target(level);
    return score >= t + 8 ? 3 : (score >= t + 4 ? 2 : (score >= t ? 1 : 0));
  }

  /// The same questions every time you play level [level].
  static Random random(int level) => Random(level * 7919 + 1);
}

// ============================================================================ what comes next

class SeriesPuzzle {
  const SeriesPuzzle({required this.shown, required this.answer, required this.options, required this.rule});

  /// The numbers shown, oldest first.
  final List<int> shown;
  final int answer;

  /// Four different choices, one of them [answer].
  final List<int> options;

  /// Plain explanation shown after answering.
  final String rule;
}

/// Number patterns. Difficulty picks from more pattern kinds as [level] rises, and from level 12
/// the numbers keep growing (endless levels, see [SeriesLevels]).
class SeriesGenerator {
  SeriesGenerator([Random? random]) : _r = random ?? Random();

  final Random _r;

  int _between(int lo, int hi) => lo + _r.nextInt(hi - lo + 1);

  SeriesPuzzle next(int level) {
    final kinds = level < 3 ? 2 : (level < 6 ? 4 : (level < 10 ? 6 : 8));
    final kind = _r.nextInt(kinds);
    final scale = 1 + level ~/ 12; // bigger starts and steps later on
    final List<int> seq; // 6 numbers: 5 shown + the answer
    final String rule;
    switch (kind) {
      case 0: // add the same amount
        final a = _between(1, 20 * scale);
        final d = _between(2, 12 * scale);
        seq = [for (var i = 0; i < 6; i++) a + d * i];
        rule = 'Add $d each time.';
      case 1: // subtract the same amount
        final d = _between(2, 9 * scale);
        final a = d * 6 + _between(1, 30 * scale);
        seq = [for (var i = 0; i < 6; i++) a - d * i];
        rule = 'Take away $d each time.';
      case 2: // multiply
        final a = _between(1, 4);
        final m = _between(2, 3);
        seq = [for (var i = 0; i < 6; i++) a * pow(m, i).toInt()];
        rule = 'Multiply by $m each time.';
      case 3: // the gap grows by one
        final a = _between(1, 10 * scale);
        final g = _between(1, 4 * scale);
        seq = [a];
        for (var i = 0; i < 5; i++) {
          seq.add(seq.last + g + i);
        }
        rule = 'The gap grows by 1: +$g, +${g + 1}, +${g + 2}…';
      case 4: // squares
        final s = _between(1, 6 * scale);
        seq = [for (var i = 0; i < 6; i++) (s + i) * (s + i)];
        rule = 'Square numbers: $s², ${s + 1}², ${s + 2}²…';
      case 5: // each number is the sum of the two before
        final a = _between(1, 5 * scale);
        final b = _between(a, a + 5 * scale);
        seq = [a, b];
        while (seq.length < 6) {
          seq.add(seq[seq.length - 1] + seq[seq.length - 2]);
        }
        rule = 'Each number is the sum of the two before it.';
      case 6: // two steps, again and again
        final up = _between(3, 9 * scale);
        final down = _between(1, up - 1);
        seq = [_between(1, 20 * scale)];
        while (seq.length < 6) {
          seq.add(seq.length.isOdd ? seq.last + up : seq.last - down);
        }
        rule = 'Add $up, then take away $down, and repeat.';
      default: // double, then add
        final k = _between(1, 5);
        seq = [_between(1, 5)];
        while (seq.length < 6) {
          seq.add(seq.last * 2 + k);
        }
        rule = 'Double it, then add $k.';
    }
    final answer = seq.last;
    return SeriesPuzzle(
      shown: seq.sublist(0, 5),
      answer: answer,
      options: _options(answer, seq[4]),
      rule: rule,
    );
  }

  /// The answer plus three near misses, positive and all different, shuffled.
  List<int> _options(int answer, int previous) {
    final set = <int>{answer};
    final gap = (answer - previous).abs().clamp(1, 1000);
    final candidates = [
      answer + 1, answer - 1, answer + 2, answer - 2,
      answer + gap, answer - gap, previous + 1, answer + 10, answer * 2,
    ]..shuffle(_r);
    for (final c in candidates) {
      if (set.length == 4) break;
      if (c > 0) set.add(c);
    }
    var extra = answer + 3;
    while (set.length < 4) {
      set.add(extra++);
    }
    return set.toList()..shuffle(_r);
  }
}

/// What comes next levels: 5 series each, starting [start] steps in, so every level is a
/// little harder than the one before. 3 right passes; 4 and 5 give 2 and 3 stars.
abstract final class SeriesLevels {
  static const rounds = 5;

  static int start(int level) => level - 1;

  /// 0 = not passed.
  static int stars(int right) => right >= 5 ? 3 : (right == 4 ? 2 : (right == 3 ? 1 : 0));

  /// The same series every time you play level [level].
  static Random random(int level) => Random(level * 7919 + 2);
}

// ============================================================================ think different

class Riddle {
  const Riddle(this.question, this.hint, this.answer);

  final String question;
  final String hint;
  final String answer;
}

/// Lateral-thinking and logic puzzles. Each answer is checked by hand (see the test file).
const riddles = <Riddle>[
  Riddle(
    'Two coins add up to ₹30. One of them is not a ₹10 coin. What are the two coins?',
    'Read "one of them" very carefully.',
    'A ₹20 coin and a ₹10 coin. The ₹20 one is the coin that is not ₹10.',
  ),
  Riddle(
    'A clock shows 3:15. What is the angle between the hour and minute hands?',
    'The hour hand doesn\'t stay on the 3.',
    '7.5°. The minute hand is on the 3, and the hour hand has moved a quarter of the way to the 4 (a quarter of 30°).',
  ),
  Riddle(
    'A patch of water lilies doubles in size every day. It covers the whole lake on day 30. On which day did it cover half the lake?',
    'Think backwards from day 30.',
    'Day 29. It doubles once more to cover the whole lake on day 30.',
  ),
  Riddle(
    'A drawer has 10 black socks and 10 white socks. In the dark, how many socks must you take to be sure of a matching pair?',
    'There are only two colours.',
    '3. With two colours, any three socks must include two of the same colour.',
  ),
  Riddle(
    'In a race, you overtake the runner in second place. What place are you in now?',
    'Whose place did you take?',
    'Second. You took their place; the leader is still ahead of you.',
  ),
  Riddle(
    'A pen and a notebook cost ₹110 together. The notebook costs ₹100 more than the pen. How much is the pen?',
    'The quick answer, ₹10, is wrong. Check it.',
    '₹5. Then the notebook is ₹105, and 5 + 105 = 110.',
  ),
  Riddle(
    'If 5 machines make 5 bottles in 5 minutes, how long do 100 machines take to make 100 bottles?',
    'How long does one machine take for one bottle?',
    '5 minutes. Each machine makes one bottle in 5 minutes, all working at the same time.',
  ),
  Riddle(
    'Six friends meet and each shakes hands once with every other friend. How many handshakes is that?',
    'Each handshake involves two people.',
    '15. Each of the 6 shakes 5 hands: 6 × 5 = 30, and every handshake was counted twice.',
  ),
  Riddle(
    'Some months have 31 days and some have 30. How many months have 28 days?',
    'It doesn\'t say "only 28".',
    'All 12. Every month has at least 28 days.',
  ),
  Riddle(
    'What is the largest number of pieces you can cut a round cake into with 3 straight cuts? Pieces can\'t be moved between cuts.',
    'Not every cut has to be from the top.',
    '8. Two cuts from the top crossing in the middle make 4, then one cut through the side, parallel to the plate, doubles them.',
  ),
  Riddle(
    'Three switches outside a closed room control three bulbs inside. You can open the door only once. How do you find which switch controls which bulb?',
    'A bulb tells you more than just on or off.',
    'Turn on switch 1 for a few minutes, turn it off, turn on switch 2, then go in. The lit bulb is 2, the warm dark bulb is 1, the cold dark bulb is 3.',
  ),
  Riddle(
    'Two ropes each take exactly 60 minutes to burn, but they burn unevenly. How can you measure 45 minutes?',
    'A rope lit at both ends burns out in half the time.',
    'Light rope A at both ends and rope B at one end. When A burns out (30 min), light the other end of B. It burns out 15 minutes later: 45 in total.',
  ),
  Riddle(
    'A father is four times as old as his son. In 20 years he will be twice as old as his son. How old is the son now?',
    'Write both ages 20 years from now.',
    '10. The father is 40; in 20 years they are 60 and 30.',
  ),
  Riddle(
    'What comes next: 1, 11, 21, 1211, 111221, …?',
    'Read each number out loud, digit by digit.',
    '312211. Each number describes the one before: 111221 is "three 1s, two 2s, one 1".',
  ),
  Riddle(
    'A surgeon looks at a boy and says, "I can\'t operate on him, he is my son." The surgeon is not the boy\'s father. How?',
    'Who else could be his parent?',
    'The surgeon is his mother.',
  ),
  Riddle(
    'You have 9 balls that look the same; one is slightly heavier. With a balance scale, what is the fewest weighings that always finds the heavy one?',
    'Split into three groups, not two.',
    '2. Weigh 3 against 3: the heavier side, or the 3 left out if they balance, holds it. Then weigh 1 against 1 from that group the same way.',
  ),
  Riddle(
    'A man pushes his car to a hotel and tells the owner he is bankrupt. Why?',
    'Not every car runs on petrol.',
    'He is playing a board game where you buy properties; his piece is a little car.',
  ),
  Riddle(
    'What gets wetter the more it dries?',
    'You use it after a bath.',
    'A towel.',
  ),
  Riddle(
    'Which is heavier: a kilogram of iron or a kilogram of cotton?',
    'Look at the units.',
    'Neither. Both weigh one kilogram.',
  ),
  Riddle(
    'A number is doubled, then 4 is added, and the result is 20. What was the number?',
    'Undo the steps in reverse order.',
    '8. Take away 4 to get 16, then halve it.',
  ),
  Riddle(
    'I have cities but no houses, forests but no trees, and rivers but no water. What am I?',
    'You might fold me up and keep me in a car.',
    'A map.',
  ),
  Riddle(
    'A farmer has 17 goats. All but 9 run away. How many are left?',
    'Read "all but" slowly.',
    '9. "All but 9" ran away, so 9 stayed.',
  ),
  Riddle(
    'How many times can you take 5 away from 25?',
    'After the first time, is it still 25?',
    'Once. After that you are taking 5 away from 20.',
  ),
  Riddle(
    'You walk into a cold, dark room with one match. There is a candle, an oil lamp and a gas stove. What do you light first?',
    'What do you need before you can light any of them?',
    'The match.',
  ),
  Riddle(
    'Mary\'s mother has four children: April, May, June and who?',
    'Read the first two words again.',
    'Mary.',
  ),
  Riddle(
    'Divide 30 by half and add 10. What do you get?',
    'Dividing by half is not the same as halving.',
    '70. 30 ÷ ½ = 60, and 60 + 10 = 70.',
  ),
  Riddle(
    'What comes next: 2, 3, 5, 7, 11, 13, …?',
    'Each one can only be divided by 1 and itself.',
    '17. They are the prime numbers.',
  ),
  Riddle(
    'What comes next: J, F, M, A, M, J, J, …?',
    'Think of a calendar.',
    'A, for August. They are the first letters of the months.',
  ),
  Riddle(
    'What comes next: O, T, T, F, F, S, S, E, …?',
    'Count out loud.',
    'N, for Nine. They are the first letters of One, Two, Three…',
  ),
  Riddle(
    'A doctor gives you 3 tablets and says to take one every half hour. How long until they are all gone?',
    'When do you take the first one?',
    '1 hour. One now, one after 30 minutes and the last after 60.',
  ),
  Riddle(
    'A brick weighs 1 kg plus half a brick. How much does one brick weigh?',
    'If half a brick weighs 1 kg…',
    '2 kg. The 1 kg must be the other half of the brick.',
  ),
  Riddle(
    'A snail at the bottom of a 10 m well climbs 3 m every day and slips back 2 m every night. On which day does it get out?',
    'On its last day it doesn\'t slip back.',
    'Day 8. After 7 days and nights it is 7 m up; on day 8 it climbs to 10 m and is out.',
  ),
  Riddle(
    'How many 9s do you write when you write every number from 1 to 100?',
    'Count the tens digits too.',
    '20. Ten in the ones place (9, 19 … 99) and ten in the tens place (90 … 99).',
  ),
  Riddle(
    'There are three apples and you take away two. How many apples do you have?',
    'Who is holding them now?',
    '2. You took them.',
  ),
  Riddle(
    'Two fathers and two sons go fishing. Each catches one fish, but only three fish are caught. How?',
    'One person can be a father and a son.',
    'There are only three people: a grandfather, his son and his grandson.',
  ),
  Riddle(
    'What can you hold in your right hand but never in your left hand?',
    'It is part of you.',
    'Your left hand (or your left elbow).',
  ),
  Riddle(
    'The more you take, the more you leave behind. What are they?',
    'Think of walking on a beach.',
    'Footsteps.',
  ),
  Riddle(
    'A man is 32 years old but has had only 8 birthdays. How?',
    'Some dates don\'t come every year.',
    'He was born on 29 February, which comes only in leap years: once every 4 years.',
  ),
  Riddle(
    'How can you add eight 8s to get 1000?',
    '888 is a good start.',
    '888 + 88 + 8 + 8 + 8 = 1000.',
  ),
  Riddle(
    'What comes next: 1, 2, 6, 24, 120, …?',
    'Look at what each number is multiplied by.',
    '720. Multiply by 2, then 3, 4, 5, and now 6.',
  ),
  Riddle(
    'When I was 6, my sister was half my age. Now I am 40. How old is my sister?',
    'The gap between two ages never changes.',
    '37. She was 3 when I was 6, so she is always 3 years younger.',
  ),
  Riddle(
    'What comes once in a minute, twice in a moment and never in a thousand years?',
    'Look at the spelling.',
    'The letter M.',
  ),
  Riddle(
    'Forward I am heavy, backward I am not. What am I?',
    'Spell it backwards.',
    'TON. Backwards it spells NOT.',
  ),
  Riddle(
    'In a line of children, Ravi is 7th from the front and 7th from the back. How many children are in the line?',
    'Don\'t count Ravi twice.',
    '13. Six in front of him, six behind him, and Ravi.',
  ),
  Riddle(
    'A clock takes 5 seconds to strike 6. How long does it take to strike 12?',
    'Count the gaps between the strikes, not the strikes.',
    '11 seconds. 6 strikes have 5 gaps of 1 second; 12 strikes have 11 gaps.',
  ),
  Riddle(
    'It takes 12 minutes to cut a log into 4 pieces. At the same speed, how long does it take to cut it into 8 pieces?',
    'Count the cuts, not the pieces.',
    '28 minutes. 4 pieces need 3 cuts (4 minutes each); 8 pieces need 7 cuts.',
  ),
  Riddle(
    'What is 1 + 2 + 3 + … + 100?',
    'Pair the first number with the last one.',
    '5050. 1 + 100, 2 + 99 … make 50 pairs of 101.',
  ),
  Riddle(
    'A man looks at a photo and says: "Brothers and sisters I have none, but that man\'s father is my father\'s son." Who is in the photo?',
    'Who is "my father\'s son"?',
    'His son. "My father\'s son" is the man himself, so the man in the photo is his son.',
  ),
  Riddle(
    'If you multiply all the numbers on a phone keypad together, what do you get?',
    'Look at every key.',
    '0. The 0 key makes the whole product zero.',
  ),
  Riddle(
    'Can a man legally marry his widow\'s sister?',
    'What is a widow?',
    'No. If he has a widow, he is dead.',
  ),
];
