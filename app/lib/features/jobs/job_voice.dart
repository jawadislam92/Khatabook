// Reads the spoken answers of "Speak a job". Nothing here saves anything:
// the answers fill the New job form, which the person checks and saves.
import '../kharcha/voice_parser.dart';
import 'jobs_models.dart';

/// What was said for each question. Empty means skipped.
class JobAnswers {
  JobAnswers({
    this.customer = '',
    this.work = '',
    this.when = '',
    this.team = '',
    this.address = '',
    this.price = '',
  });
  String customer, work, when, team, address, price;
}

const _weekdays = {
  'monday': 1,
  'somwar': 1,
  'peer': 1,
  'pir': 1,
  'tuesday': 2,
  'mangal': 2,
  'mangalwar': 2,
  'wednesday': 3,
  'budh': 3,
  'budhwar': 3,
  'thursday': 4,
  'jumeraat': 4,
  'jumerat': 4,
  'jumairat': 4,
  'friday': 5,
  'juma': 5,
  'jumma': 5,
  'saturday': 6,
  'hafta': 6,
  'hafte': 6,
  'sanichar': 6,
  'sunday': 7,
  'itwar': 7,
  'itwaar': 7,
};

const _months = {
  'jan': 1,
  'january': 1,
  'feb': 2,
  'february': 2,
  'mar': 3,
  'march': 3,
  'apr': 4,
  'april': 4,
  'may': 5,
  'jun': 6,
  'june': 6,
  'jul': 7,
  'july': 7,
  'aug': 8,
  'august': 8,
  'sep': 9,
  'sept': 9,
  'september': 9,
  'oct': 10,
  'october': 10,
  'nov': 11,
  'november': 11,
  'dec': 12,
  'december': 12,
};

const _small = {
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'ek': 1,
  'do': 2,
  'teen': 3,
  'char': 4,
  'chaar': 4,
  'panch': 5,
  'paanch': 5,
  'chhe': 6,
  'saat': 7,
  'aath': 8,
  'nau': 9,
  'das': 10,
  'gyarah': 11,
  'barah': 12,
};

/// "tomorrow at 10 am", "kal subah 10 baje", "Monday 3 pm", "15 December
/// 11". A job is in the future, so "kal" here means tomorrow. Returns null
/// when no day and no time was understood. A day without a time keeps
/// [defaultHour]; a time without a day is today, or tomorrow once passed.
DateTime? parseSpokenWhen(String raw, DateTime now, {int defaultHour = 10}) {
  final text = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[,.!?]'), ' ')
      .replaceAllMapped(
        RegExp(r'(\d)(am|pm|a\.m|p\.m)'),
        (m) => '${m[1]} ${m[2]}',
      );
  final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  bool has(String s) => s.split(' ').any(words.contains);

  DateTime? day;
  final today = DateTime(now.year, now.month, now.day);
  if (has('parson parso')) {
    day = today.add(const Duration(days: 2));
  } else if (has('tomorrow kal')) {
    day = today.add(const Duration(days: 1));
  } else if (has('today aaj aj')) {
    day = today;
  }
  for (final w in words) {
    final wd = _weekdays[w];
    if (wd != null) {
      var add = (wd - now.weekday) % 7;
      if (add == 0) add = 7;
      if (has('next agle agla')) add = add < 7 ? add + 7 : add;
      day = today.add(Duration(days: add));
    }
  }
  // "15 december", "december 15", "15th dec"
  int? dateNum;
  int? month;
  for (var i = 0; i < words.length; i++) {
    final m = _months[words[i]];
    if (m == null) continue;
    month = m;
    int? n(String? w) => w == null
        ? null
        : int.tryParse(w.replaceAll(RegExp(r'(st|nd|rd|th)$'), ''));
    dateNum =
        n(i > 0 ? words[i - 1] : null) ??
        n(i + 1 < words.length ? words[i + 1] : null);
  }
  if (month != null && dateNum != null && dateNum >= 1 && dateNum <= 31) {
    var d = DateTime(now.year, month, dateNum);
    if (d.isBefore(today)) d = DateTime(now.year + 1, month, dateNum);
    day = d;
  }

  // The time: a number before am/pm/baje/o'clock, or after "at".
  int? hour;
  var minute = 0;
  final clock = RegExp(r'^(\d{1,2})(?::(\d{2}))?$');
  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    final next = i + 1 < words.length ? words[i + 1] : '';
    final prev = i > 0 ? words[i - 1] : '';
    final c = clock.firstMatch(w);
    final value = c != null ? int.parse(c[1]!) : _small[w];
    if (value == null || value > 23) continue;
    final marked = 'am pm baje bajay o\'clock oclock'.split(' ').contains(next);
    final after = prev == 'at' || prev == 'around' || prev == 'by';
    if (c?[2] != null || marked || after) {
      // A date number like "15 december" is not a time.
      if (_months.containsKey(next) || _months.containsKey(prev)) continue;
      hour = value;
      minute = c?[2] != null ? int.parse(c![2]!) : 0;
      if (minute > 59) minute = 0;
      final pm =
          next == 'pm' ||
          has('pm shaam sham raat evening night afternoon dopahar dopehar');
      final am = next == 'am' || has('am subah morning');
      if (pm && hour < 12) hour += 12;
      if (am && hour == 12) hour = 0;
      // "4 baje" with no morning or evening: work hours, so 1 to 7 is pm.
      if (!pm && !am && hour >= 1 && hour <= 7) hour += 12;
      break;
    }
  }
  if (day == null && hour == null) return null;
  if (day == null) {
    final at = DateTime(today.year, today.month, today.day, hour!, minute);
    return at.isAfter(now) ? at : at.add(const Duration(days: 1));
  }
  return DateTime(day.year, day.month, day.day, hour ?? defaultHour, minute);
}

/// The kind of job from the work said: camera words mean CCTV, panel or
/// inverter words mean solar; repair words mean a service visit.
JobType? guessJobType(String work) {
  final w = work.toLowerCase();
  final cctv = RegExp(r'cctv|camera|dvr|nvr|کیمرہ|کیمرا').hasMatch(w);
  final solar = RegExp(r'solar|panel|inverter|battery|سولر|پینل').hasMatch(w);
  final fix = RegExp(
    r'repair|fix|service|check|not working|kharab|theek|clean|مرمت|خراب',
  ).hasMatch(w);
  if (cctv) return fix ? JobType.cctvRepair : JobType.cctvInstall;
  if (solar) return fix ? JobType.solarService : JobType.solarInstall;
  return null;
}

/// "15000", "pandrah hazaar", "fifteen thousand rupees". Null if unclear.
int? parseSpokenAmount(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final r = parseVoiceAll('$t estimate', now: DateTime(2000));
  if (r.unclear.isNotEmpty || r.entries.length != 1) return null;
  return r.entries.single.paisa;
}

/// Names from [names] that were said, matched on a whole first or full
/// name. Used only to tick team members; the form is checked before save.
List<String> namesSaid(String heard, Iterable<String> names) {
  final said = heard
      .toLowerCase()
      .split(RegExp(r'[\s,]+|\band\b|\baur\b'))
      .where((w) => w.isNotEmpty)
      .toSet();
  return [
    for (final n in names)
      if (n.trim().isNotEmpty &&
          (said.contains(n.toLowerCase().trim()) ||
              said.contains(n.toLowerCase().trim().split(' ').first) ||
              heard.toLowerCase().contains(n.toLowerCase().trim())))
        n,
  ];
}
