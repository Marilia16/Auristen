import 'package:auristen/stats/listen_tracker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Simulates progress ticks every [step] ms of real time.
class Tick {
  DateTime now = DateTime(2026, 3, 4, 10);
  void advance(int ms) => now = now.add(Duration(milliseconds: ms));
}

void main() {
  ListenTracker tracker({int duration = 200000}) => ListenTracker(
    trackId: 1,
    durationMs: duration,
    startedAt: DateTime(2026, 3, 4, 10).millisecondsSinceEpoch,
    title: 'Faixa',
    artist: 'Artista',
    album: 'Álbum',
    genre: 'Rock',
  );

  void listen(
    ListenTracker t,
    List<int> positions,
    Tick tick, {
    int step = 500,
  }) {
    for (final ms in positions) {
      tick.advance(step);
      t.onPosition(Duration(milliseconds: ms), now: tick.now);
    }
  }

  test('tempo pausado não conta', () {
    final t = tracker();
    final tick = Tick();
    t.resume(now: tick.now);
    listen(t, [0, 500, 1000, 1500], tick);
    expect(t.listenedMs, 1500);

    t.pause();
    listen(t, [2000, 3000, 5000], tick);
    expect(t.listenedMs, 1500, reason: 'posições avançam, mas está pausado');

    t.resume(now: tick.now);
    // First tick after resuming only re-establishes the baseline.
    listen(t, [5000, 5500, 6000], tick, step: 500);
    expect(t.listenedMs, 2500);
  });

  test('busca na barra de progresso não soma o salto', () {
    final t = tracker();
    final tick = Tick();
    t.resume(now: tick.now);
    listen(t, [0, 500, 1000], tick);
    tick.advance(200);
    t.onSeek(const Duration(seconds: 120), now: tick.now);
    listen(t, [120500, 121000], tick);
    expect(t.listenedMs, 2000);
  });

  test('salto grande sem aviso também é ignorado', () {
    final t = tracker();
    final tick = Tick();
    t.resume(now: tick.now);
    listen(t, [0, 500], tick);
    tick.advance(500);
    t.onPosition(const Duration(seconds: 90), now: tick.now);
    expect(t.listenedMs, 500);
  });

  test('repetição/loop não conta o recuo nem duplica', () {
    final t = tracker(duration: 10000);
    final tick = Tick();
    t.resume(now: tick.now);
    listen(t, [for (var ms = 0; ms <= 9000; ms += 500) ms], tick);
    // loop: a posição volta ao início
    listen(t, [200, 700, 1200], tick);
    expect(t.listenedMs, 10000);
    expect(t.isCounted, isTrue);
  });

  test('concluída só com pelo menos 50% da duração', () {
    final below = tracker(duration: 100000);
    final tick = Tick();
    below.resume(now: tick.now);
    listen(below, [0, 20000, 40000, 49000], tick, step: 20000);
    final belowSession = below.finish()!;
    expect(belowSession.counted, isFalse);
    expect(
      belowSession.listenedMs,
      49000,
      reason: 'tempo é somado mesmo abaixo de 50%',
    );

    final atHalf = tracker(duration: 100000);
    final tick2 = Tick();
    atHalf.resume(now: tick2.now);
    listen(atHalf, [0, 25000, 50000], tick2, step: 25000);
    expect(atHalf.finish()!.counted, isTrue, reason: '50% exatos contam');
  });

  test('nada ouvido não gera linha no histórico', () {
    final t = tracker();
    expect(t.finish(), isNull);
    final tick = Tick();
    t.resume(now: tick.now);
    tick.advance(100);
    t.onSeek(const Duration(seconds: 10), now: tick.now);
    expect(t.finish(), isNull);
  });

  test('sessão guarda cópia dos dados e o dia local', () {
    final t = tracker(duration: 120000);
    final tick = Tick();
    t.resume(now: tick.now);
    listen(t, [0, 10000, 20000], tick, step: 10000);
    final session = t.finish(now: DateTime(2026, 3, 4, 23, 30))!;
    expect(session.day, '2026-03-04');
    expect(session.title, 'Faixa');
    expect(session.artist, 'Artista');
    expect(session.album, 'Álbum');
    expect(session.genre, 'Rock');
    expect(session.trackId, 1);
    expect(session.listenedMs, 20000);
    expect(session.counted, isFalse);
  });

  test('tempo ouvido não passa da duração da faixa', () {
    final t = tracker(duration: 10000);
    final tick = Tick();
    t.resume(now: tick.now);
    listen(t, [0, 4000, 8000, 10000, 10000], tick, step: 4000);
    expect(t.listenedMs, 10000);
  });
}
