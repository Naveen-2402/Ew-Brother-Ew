/// Keys of the `settings` table. MUST match android/.../data/Keys.kt.
/// Defaults live on the native side (inserted when the database is created/opened).
class SettingsKeys {
  const SettingsKeys._();

  static const monitorOn = 'monitor_on';
  static const bubbleOn = 'bubble_on';
  static const bubbleSize = 'bubble_size';
  static const intervalInstagram = 'interval_instagram';
  static const intervalYoutube = 'interval_youtube';
  static const pauseSeconds = 'pause_seconds';
  static const limitOn = 'limit_on';
  static const limitReels = 'limit_reels';
  static const limitAction = 'limit_action';
  static const dayResetHour = 'day_reset_hour';
  static const dayResetNext = 'day_reset_next';
  static const messages = 'pause_messages';
  static const interruptOn = 'interrupt_on';
  static const focusOn = 'focus_on';
  static const focusStart = 'focus_start';
  static const focusEnd = 'focus_end';
  static const focusApps = 'focus_apps';
  static const timerMinutes = 'timer_minutes';
  static const timerBreak = 'timer_break';
  static const timerAuto = 'timer_auto';
  static const timerBlock = 'timer_block';
  static const timerSeen = 'timer_seen';
  static const earnReels = 'earn_reels';
  static const limitBonus = 'limit_bonus';
  static const statusNotifOn = 'status_notif_on';
  static const morningOn = 'morning_on';
  static const morningTime = 'morning_time';
  static const eveningOn = 'evening_on';
  static const eveningTime = 'evening_time';
  static const weeklyOn = 'weekly_on';
  static const theme = 'theme';
  static const designedNotifs = 'designed_notifs';
  static const extraReelIds = 'extra_reel_ids';

  /// The Tonight page's one reminder: when (epoch millis, 0 = none), and its title and where to look.
  static const skyRemindAt = 'sky_remind_at';
  static const skyRemindText = 'sky_remind_text';

  // Flutter only: the native side never reads these.
  static const celebrationsOn = 'celebrations_on';
  static const gameSounds = 'game_sounds';

  /// Written with AppController.remember (no native reload): what was already celebrated, and
  /// one-time tips.
  static const celebratedDay = 'celebrated_day';
  static const celebratedMilestones = 'celebrated_milestones';
  static const tipWhySeen = 'tip_why_seen';

  /// The picture on top of Today (swiped), what its lower half is drawn as, and the Tasks page.
  static const todayView = 'today_view';
  static const homeLook = 'home_look';
  static const tasksLook = 'tasks_look';

  /// Whether the drawn skies follow the clock or are always day or always night.
  static const skyTime = 'sky_time';

  /// The Tonight page: what it is drawn as, the city it looks from (empty: guessed), or
  /// the phone's own place ("13.1,80.3", used instead of the city), and whether that was asked for.
  static const tonightLook = 'tonight_look';
  static const skyCity = 'sky_city';
  static const skyHere = 'sky_here';
  static const skyAsked = 'sky_asked';

  /// What was seen for real and when ("jupiter=2026-12-25;Ori=2026-12-26").
  static const skySeen = 'sky_seen';

  /// What the pages Last time and Letters are drawn as, and a letter begun but not sealed yet.
  static const lastLook = 'last_look';
  static const lettersLook = 'letters_look';
  static const letterDraft = 'letter_draft';

  /// The habit picked on the Sunday review to focus on (its id), pinned on Today.
  static const focusHabit = 'focus_habit';

  /// The last day the Monday / 1st-of-the-month line on Today was closed.
  static const freshStartSeen = 'fresh_start_seen';
}
