// Spoken answers for "Speak a job" become a date, a type, a price and team
// names. The form is always checked before the job is saved.
import 'package:duebook/features/jobs/job_voice.dart';
import 'package:duebook/features/jobs/jobs_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Tuesday 15 December 2026, 9:00.
  final now = DateTime(2026, 12, 15, 9);
  test('when the team should go', () {
    final cases = {
      'tomorrow at 10 am': DateTime(2026, 12, 16, 10),
      'kal subah 10 baje': DateTime(2026, 12, 16, 10),
      'kal shaam 5 baje': DateTime(2026, 12, 16, 17),
      'today 3 pm': DateTime(2026, 12, 15, 15),
      'aaj 4 baje': DateTime(2026, 12, 15, 16),
      'Monday at 11': DateTime(2026, 12, 21, 11),
      'jumma 2 pm': DateTime(2026, 12, 18, 14),
      '20 December at 9:30 am': DateTime(2026, 12, 20, 9, 30),
      'December 20': DateTime(2026, 12, 20, 10),
      'parson': DateTime(2026, 12, 17, 10),
      'at 8 am': DateTime(2026, 12, 16, 8),
      'at 11 am': DateTime(2026, 12, 15, 11),
    };
    cases.forEach((said, want) {
      expect(parseSpokenWhen(said, now), want, reason: said);
    });
    expect(parseSpokenWhen('as soon as possible', now), isNull);
  });
  test('job type from the work', () {
    expect(guessJobType('install 4 cameras at the shop'), JobType.cctvInstall);
    expect(guessJobType('camera not working'), JobType.cctvRepair);
    expect(guessJobType('solar panels lagane hain'), JobType.solarInstall);
    expect(guessJobType('inverter repair'), JobType.solarService);
    expect(guessJobType('wiring'), isNull);
  });
  test('price', () {
    expect(parseSpokenAmount('15000'), 1500000);
    expect(parseSpokenAmount('pandrah hazaar'), 1500000);
    expect(parseSpokenAmount('fifteen thousand rupees'), 1500000);
    expect(parseSpokenAmount('not sure'), isNull);
    expect(parseSpokenAmount(''), isNull);
  });
  test('team names said', () {
    final team = ['Bilal Khan', 'Asif', 'Zubair Ahmed'];
    expect(namesSaid('Bilal and Asif', team), ['Bilal Khan', 'Asif']);
    expect(namesSaid('zubair ahmed', team), ['Zubair Ahmed']);
    expect(namesSaid('nobody yet', team), isEmpty);
  });
}
