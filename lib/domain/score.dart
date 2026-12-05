/// F11 daily score, 0 to 100.
///
/// Habits done (weight 40), top tasks done (30) and reels (30, full marks at 0 reels,
/// zero at the limit). Parts with nothing to measure (no habits, no tasks) are left
/// out and the rest are scaled up, so an empty day isn't punished.
int dailyScore({
  required int habitsDone,
  required int habitsTotal,
  required int topDone,
  required int topTotal,
  required int reels,
  required int limit,
}) {
  var weight = 0.0;
  var points = 0.0;
  if (habitsTotal > 0) {
    weight += 40;
    points += 40 * habitsDone / habitsTotal;
  }
  if (topTotal > 0) {
    weight += 30;
    points += 30 * topDone / topTotal;
  }
  weight += 30;
  points += 30 * (1 - (reels / (limit <= 0 ? 100 : limit)).clamp(0.0, 1.0));
  return (100 * points / weight).round().clamp(0, 100);
}

/// Brain mood thresholds from the spec: 0, 50, 100, 200 reels.
enum BrainMood { fresh, meh, melting, fried }

BrainMood moodFor(int reels) {
  if (reels >= 200) return BrainMood.fried;
  if (reels >= 100) return BrainMood.melting;
  if (reels >= 50) return BrainMood.meh;
  return BrainMood.fresh;
}

/// The whole day's mood: reels pull it down ([moodFor]); habits and top tasks lift it one step
/// at half done, two when everything is done.
BrainMood dayMood({
  required int reels,
  required int habitsDone,
  required int habitsTotal,
  required int topDone,
  required int topTotal,
}) {
  final parts = [if (habitsTotal > 0) habitsDone / habitsTotal, if (topTotal > 0) topDone / topTotal];
  final lift = parts.isEmpty
      ? 0
      : parts.every((p) => p >= 1)
          ? 2
          : parts.any((p) => p >= 0.5)
              ? 1
              : 0;
  return BrainMood.values[(moodFor(reels).index - lift).clamp(0, 3)];
}

/// The mascot's face on Today.
enum MascotMood { sleepy, calm, happy, cheering, worried, ew }

/// From the day so far: at or past the limit "ew", close to it "worried", everything done
/// "cheering", half done "happy", early morning or late night with nothing done "sleepy",
/// otherwise "calm".
MascotMood mascotMoodFor({
  required int reels,
  required int limit,
  required int habitsDone,
  required int habitsTotal,
  required int topDone,
  required int topTotal,
  required int hour,
}) {
  final cap = limit <= 0 ? 100 : limit;
  if (reels >= cap) return MascotMood.ew;
  if (reels >= cap * 0.75) return MascotMood.worried;
  final total = habitsTotal + topTotal;
  final done = habitsDone + topDone;
  if (total > 0 && done >= total) return MascotMood.cheering;
  if (total > 0 && done * 2 >= total) return MascotMood.happy;
  if (done == 0 && (hour < 7 || hour >= 23)) return MascotMood.sleepy;
  return MascotMood.calm;
}

String moodLine(BrainMood m) => switch (m) {
      BrainMood.fresh => 'Brain: fresh',
      BrainMood.meh => 'Brain: getting mushy',
      BrainMood.melting => 'Brain: melting',
      BrainMood.fried => 'Brain: fried. Ew.',
    };
