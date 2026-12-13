import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'flame_dashboard.dart';
import 'flame_status.dart';
import 'home_tab.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 기록 경로가 "이 기기에서 방금 기록했다"고 알리는 얇은 손잡이. 대시보드
/// State 가 하나 갖고, 기록·수정·삭제 직후 [arm]만 부른다. 어떤 연출을 할지는
/// [RecordRevealHost]가 값이 늘었는지 줄었는지로 고른다.
class RecordRevealController {
  bool _armed = false;
  Completer<void>? _running;

  /// 다음 값 변화를 연출한다. 홈이 안 보이면 보일 때까지 이전 값을 붙든다.
  /// [arm] 없이 바뀐 값(다른 기기 동기화, 목표 수정 등)은 바로 최종 값으로 간다.
  void arm() => _armed = true;

  /// 연출이 움직이는 중인지.
  bool get isRevealing => _running != null;

  /// 지금 돌거나 다음 프레임에 시작하는 연출이 끝날 때까지 기다린다. 다음
  /// 프레임에 연출이 없으면(홈이 안 보임, 동작 줄이기, 바뀐 값 없음) 그 프레임
  /// 뒤에 바로 끝난다. 연출은 끝나거나 홈을 떠나거나 날짜가 바뀌거나 카드가
  /// 사라지면 반드시 풀리므로 무한정 기다리는 일은 없다.
  Future<void> whenSettled() async {
    await SchedulerBinding.instance.endOfFrame;
    final running = _running;
    if (running != null) await running.future;
  }

  void _release() {
    final running = _running;
    _running = null;
    running?.complete();
  }
}

/// 주간 줄과 카드가 지금 그려야 할 값. 연출의 목적지다.
@immutable
class RecordRevealValues {
  const RecordRevealValues({
    required this.day,
    required this.headerLabel,
    required this.intakeKcal,
    required this.goalKcal,
    required this.macros,
    required this.state,
    required this.bubbleText,
    required this.weekMark,
    required this.hasRecord,
  });

  /// 보고 있는 날짜. 바뀌면 기억한 값을 버린다.
  final DateTime day;

  /// "오늘 먹은 칼로리" / "이날 먹은 칼로리". 끝날 때 알리는 문구의 앞머리.
  final String headerLabel;

  /// 큰 숫자(탄단지 환산). 늘었는지로 전체·조용한 연출을 고른다.
  final double intakeKcal;
  final int goalKcal;

  /// 탄·단·지 순서.
  final List<MacroProgress> macros;
  final FlameState state;
  final String bubbleText;

  /// 주간 줄에서 [day] 칸의 표시.
  final FlameMarkKind weekMark;

  /// 음식이 하나라도 있는지. 0건에서 생긴 기록은 전체 연출이다.
  final bool hasRecord;

  bool _sameDayAs(RecordRevealValues o) =>
      day.year == o.day.year &&
      day.month == o.day.month &&
      day.day == o.day.day;

  bool _sameGoalAs(RecordRevealValues o) {
    if (goalKcal != o.goalKcal || macros.length != o.macros.length) {
      return false;
    }
    for (var i = 0; i < macros.length; i++) {
      if (macros[i].goalGrams != o.macros[i].goalGrams) return false;
    }
    return true;
  }

  /// 문구를 빼고 기록으로 바뀌는 값이 모두 같은지(동기화 에코는 같다).
  bool _sameRecordAs(RecordRevealValues o) {
    if (intakeKcal != o.intakeKcal ||
        state != o.state ||
        weekMark != o.weekMark ||
        hasRecord != o.hasRecord ||
        macros.length != o.macros.length) {
      return false;
    }
    for (var i = 0; i < macros.length; i++) {
      if (macros[i].grams != o.macros[i].grams) return false;
    }
    return true;
  }
}

/// [RecordRevealHost.builder]에 넘기는 한 순간. 둘 다 null 이면 지금 값을
/// 그대로 그린다.
@immutable
class RecordRevealFrame {
  const RecordRevealFrame({this.card, this.weekMark});

  static const still = RecordRevealFrame();

  /// `FlameDashboardCard(reveal:)`에 넘긴다.
  final FlameCardReveal? card;

  /// `WeekFlameStrip(markTransition:)`에 넘긴다.
  final FlameMarkTransition? weekMark;

  bool get isStill => card == null && weekMark == null;
}

/// 주간 줄과 대시보드 카드를 함께 감싸 기록 직후 연출을 돌린다.
///
/// 카드가 "마지막으로 보여 준 값"을 기억했다가, [RecordRevealController.arm]된
/// 변화이고 홈이 보이는 순간에만 이전 값에서 새 값으로 움직인다. 큰 숫자가
/// 늘었거나 기록이 0건에서 생기면 전체 연출(지연 300 → 숫자·막대 → 불꽃이 →
/// 말풍선 → 주간 칸), 줄면 조용한 연출(400, 한꺼번에)이다. 그 밖의 변화
/// (처음 그림, 날짜 바꾸기, 다른 기기 동기화, 목표 수정)는 바로 최종 값이다.
/// 연출 도중 홈을 떠나면 끝 값으로 두고 다시 재생하지 않는다. 동작 줄이기가
/// 켜져 있으면 움직이지 않고 햅틱 한 번과 낭독만 한다. 기억은 기기에 남기지 않는다.
///
/// 홈이 보이는지는 위의 [HomeReturnWatcher]가 내려 준 [HomeVisibility]로
/// 읽고, 없으면 [TickerMode]로 본다.
class RecordRevealHost extends StatefulWidget {
  const RecordRevealHost({
    super.key,
    required this.controller,
    required this.values,
    required this.builder,
    this.overPose,
  });

  final RecordRevealController controller;
  final RecordRevealValues values;

  /// 프레임마다 부른다. 말풍선 문구처럼 고를 때 상태가 바뀌는 값은 이 밖에서
  /// 골라 [values]로 넘긴다.
  final Widget Function(BuildContext context, RecordRevealFrame frame) builder;

  /// 넘음 모양. 비우면 카드와 같은 [FlameOverPose.session].
  final FlameOverPose? overPose;

  @override
  State<RecordRevealHost> createState() => _RecordRevealHostState();
}

class _RecordRevealHostState extends State<RecordRevealHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(vsync: this)
    ..addListener(_onTick)
    ..addStatusListener(_onStatus);

  /// 마지막으로 다 보여 준 값. 연출이 끝나야 바뀐다.
  RecordRevealValues? _shown;

  /// 돌고 있거나, 홈이 보이기를 기다리는 연출.
  _Reveal? _reveal;
  bool _hapticDone = false;

  FlameOverPose get _pose => widget.overPose ?? FlameOverPose.session;

  Duration get _elapsed {
    final r = _reveal;
    if (r == null || !r.started) return Duration.zero;
    return r.plan.total * _ctrl.value;
  }

  @override
  void didUpdateWidget(RecordRevealHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      final running = oldWidget.controller._running;
      oldWidget.controller._running = null;
      if (running != null) widget.controller._running ??= running;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    widget.controller._release();
    super.dispose();
  }

  /// 새 값과 홈이 보이는지에 맞춰 연출을 시작·유지·정리한다. 빌드마다 불러도
  /// 같은 결과다(같은 값의 다시 그리기는 진행 중인 연출을 건드리지 않는다).
  void _sync() {
    final v = widget.values;
    final c = widget.controller;
    final visible =
        HomeVisibility.maybeOf(context) ?? TickerMode.valuesOf(context).enabled;
    final shown = _shown;

    // 처음 그림, 날짜 바꾸기, 목표 수정: 연출 없이 바로 최종 값.
    if (shown == null ||
        !v._sameDayAs(shown) ||
        !v._sameGoalAs(_reveal?.to ?? shown)) {
      _drop();
      _shown = v;
      c._armed = false;
      return;
    }

    // 연출 도중 다른 탭·화면으로 가면 끝 값으로 둔다(돌아와도 다시 재생하지 않는다).
    if (_reveal?.started == true && !visible) _settle();

    final r = _reveal;
    final heading = r?.to ?? shown;
    if (!v._sameRecordAs(heading)) {
      final waiting = r != null && !r.started;
      if (!c._armed && !waiting) {
        // 이 기기 기록이 아닌 변화(동기화 등): 바로 최종 값.
        _drop();
        _shown = v;
        return;
      }
      c._armed = false;
      // 연출 도중 또 기록하면 지금 보이는 값에서 이어 간다.
      final running = r != null && r.started;
      final from = running
          ? _displayAt(r, _elapsed)
          : _Display.of(shown, _pose);
      final before = running ? r.to : shown;
      _ctrl.stop();
      _reveal = _Reveal(
        from: from,
        before: before,
        to: v,
        plan: _Plan.of(from: from, before: before, to: v, pose: _pose),
      );
    } else if (r != null) {
      // 값이 같은 다시 그리기(동기화 에코 등): 연출은 그대로, 끝 값만 맞춘다.
      r.to = v;
    } else {
      _shown = v;
      // 바뀐 것 없는 기록은 연출할 것이 없다.
      if (visible) c._armed = false;
    }

    final next = _reveal;
    if (next != null && !next.started && visible) _start(next);
  }

  void _start(_Reveal r) {
    r.started = true;
    final plan = r.plan;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      // 동작 줄이기: 움직임 없이 최종 값. 햅틱 한 번과 낭독은 그대로 둔다.
      _reveal = null;
      _shown = r.to;
      widget.controller._release();
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        plan.haptic?.play();
        if (plan.full) _announce(r.to);
      });
      return;
    }
    _hapticDone = false;
    widget.controller._running ??= Completer<void>();
    _ctrl.duration = plan.total;
    _ctrl.forward(from: 0);
  }

  /// 연출을 끝 값으로 마친다(햅틱·낭독 없이).
  void _settle() {
    final r = _reveal;
    if (r == null) return;
    _shown = r.to;
    _drop();
  }

  /// 연출을 버린다. 보이는 값은 [_shown]이 정한다.
  void _drop() {
    _reveal = null;
    _ctrl.stop();
    widget.controller._release();
  }

  void _onTick() {
    final r = _reveal;
    final haptic = r?.plan.haptic;
    if (r == null || !r.started || haptic == null || _hapticDone) return;
    if (_elapsed >= r.plan.hapticAt) {
      _hapticDone = true;
      haptic.play();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    final r = _reveal;
    if (r == null || !r.started) return;
    setState(() {
      _reveal = null;
      _shown = r.to;
    });
    if (r.plan.full) _announce(r.to);
    widget.controller._release();
  }

  /// 전체 연출이 끝나면 한 번 알린다. 그때의 말풍선 문구로 마친다.
  void _announce(RecordRevealValues v) {
    if (!mounted || !(MediaQuery.maybeSupportsAnnounceOf(context) ?? true)) {
      return;
    }
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        '${v.headerLabel} ${v.intakeKcal.toStringAsFixed(0)}, '
        '목표 ${v.goalKcal} 킬로칼로리. ${v.bubbleText}',
        Directionality.of(context),
      ),
    );
  }

  RecordRevealFrame _frame() {
    final r = _reveal;
    if (r == null) return RecordRevealFrame.still;
    return r.frameAt(_elapsed);
  }

  _Display _displayAt(_Reveal r, Duration t) {
    final card = r.frameAt(t).card!;
    final plan = r.plan;
    double count(double a, double b, double p) =>
        lerpDouble(a, b, AppMotion.settle.transform(p))!;
    final morph = plan.morph;
    final mascotP = card.mascotProgress;
    return _Display(
      intakeKcal: count(r.from.intakeKcal, r.to.intakeKcal, card.kcalProgress),
      macroGrams: [
        for (var i = 0; i < r.to.macros.length; i++)
          count(
            r.from.macroGrams[i],
            r.to.macros[i].grams,
            card.macroProgress[i],
          ),
      ],
      look: morph == null
          ? r.from.look
          : mascotP <= 0
          ? morph.from
          : mascotP >= 1
          ? morph.to
          : morph.lookAt(mascotP),
      bubbleText: !plan.swapsBubble || card.bubbleProgress > 0
          ? r.to.bubbleText
          : r.from.bubbleText,
      weekMark: plan.week.progressAt(t) >= 0.5
          ? r.to.weekMark
          : r.from.weekMark,
    );
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) => widget.builder(context, _frame()),
    );
  }
}

/// 화면에 보이던 값. 연출의 출발점이다.
class _Display {
  const _Display({
    required this.intakeKcal,
    required this.macroGrams,
    required this.look,
    required this.bubbleText,
    required this.weekMark,
  });

  factory _Display.of(RecordRevealValues v, FlameOverPose pose) => _Display(
    intakeKcal: v.intakeKcal,
    macroGrams: [for (final m in v.macros) m.grams],
    look: FlameMascotLook.of(v.state, overPose: pose),
    bubbleText: v.bubbleText,
    weekMark: v.weekMark,
  );

  final double intakeKcal;
  final List<double> macroGrams;
  final FlameMascotLook look;
  final String bubbleText;
  final FlameMarkKind weekMark;
}

class _Reveal {
  _Reveal({
    required this.from,
    required this.before,
    required this.to,
    required this.plan,
  });

  final _Display from;

  /// 연출을 고를 때 기준이 된 값(직전에 향하던 값).
  final RecordRevealValues before;
  RecordRevealValues to;
  final _Plan plan;
  bool started = false;

  RecordRevealFrame frameAt(Duration t) => RecordRevealFrame(
    card: FlameCardReveal(
      fromIntakeKcal: from.intakeKcal,
      kcalProgress: plan.kcal.progressAt(t),
      fromMacroGrams: from.macroGrams,
      macroProgress: [for (final s in plan.macros) s.progressAt(t)],
      mascot: plan.morph,
      mascotProgress: plan.mascot.progressAt(t),
      fromBubbleText: plan.swapsBubble ? from.bubbleText : null,
      bubbleProgress: plan.bubble.progressAt(t),
    ),
    weekMark: plan.changesWeek
        ? FlameMarkTransition(
            day: to.day,
            from: from.weekMark,
            progress: plan.week.progressAt(t),
            pop: plan.full,
          )
        : null,
  );
}

/// 시간표의 한 구간.
class _Span {
  const _Span(this.start, this.end);

  final Duration start;
  final Duration end;

  double progressAt(Duration t) {
    final length = (end - start).inMicroseconds;
    if (length <= 0) return t >= end ? 1 : 0;
    return ((t - start).inMicroseconds / length).clamp(0.0, 1.0);
  }
}

/// 연출 한 번의 시간표. 시점은 홈이 보인 순간(0)부터다.
class _Plan {
  const _Plan({
    required this.full,
    required this.total,
    required this.kcal,
    required this.macros,
    required this.morph,
    required this.mascot,
    required this.swapsBubble,
    required this.bubble,
    required this.changesWeek,
    required this.week,
    required this.haptic,
    required this.hapticAt,
  });

  /// 큰 숫자가 늘었거나(또는 기록이 0건에서 생겼으면) 전체 연출, 아니면 조용한 연출.
  factory _Plan.of({
    required _Display from,
    required RecordRevealValues before,
    required RecordRevealValues to,
    required FlameOverPose pose,
  }) {
    final full =
        to.intakeKcal > before.intakeKcal ||
        (!before.hasRecord && to.hasRecord);
    final toLook = FlameMascotLook.of(to.state, overPose: pose);
    final sameLook = from.look.isStillAs(toLook);
    final changesWeek = from.weekMark != to.weekMark;

    if (!full) {
      // 조용한 연출: 지연 없이 숫자·막대·불꽃이·주간 칸을 한꺼번에. 팝·햅틱 없음.
      const all = _Span(Duration.zero, AppMotion.quiet);
      return _Plan(
        full: false,
        total: AppMotion.quiet,
        kcal: all,
        macros: [for (final _ in to.macros) all],
        morph: sameLook
            ? null
            : FlameMascotMorph(
                from: from.look,
                to: toLook,
                motion: FlameMascotMotion.quiet,
              ),
        mascot: all,
        swapsBubble: false,
        bubble: all,
        changesWeek: changesWeek,
        week: all,
        haptic: null,
        hapticAt: Duration.zero,
      );
    }

    const countStart = AppMotion.revealDelay;
    final kcal = _Span(countStart, countStart + AppMotion.countUp);
    final macros = [
      for (var i = 0; i < to.macros.length; i++)
        _Span(
          countStart + AppMotion.macroStagger * i,
          countStart + AppMotion.macroStagger * i + AppMotion.countUp,
        ),
    ];
    final morph = FlameMascotMorph(
      from: from.look,
      to: toLook,
      motion: sameLook ? FlameMascotMotion.gulp : FlameMascotMotion.grow,
    );
    final mascot = _Span(
      AppMotion.mascotStart,
      AppMotion.mascotStart + morph.duration,
    );
    // 달성이 되면 깃발이 꽂히는 순간에 햅틱·주간 칸 팝·불티가 함께 온다.
    final reaches =
        to.state == FlameState.reached && before.state != FlameState.reached;
    final flagPlanted = AppMotion.mascotStart + morph.settledAt;
    final weekStart = reaches ? flagPlanted : AppMotion.weekMarkStart;
    final week = _Span(weekStart, weekStart + AppMotion.weekMarkChange);
    final bubble = _Span(
      AppMotion.bubbleSwap,
      AppMotion.bubbleSwap + AppMotion.bubblePop,
    );
    final swapsBubble = from.bubbleText != to.bubbleText;

    final _Haptic? haptic;
    final Duration hapticAt;
    if (before.state == to.state) {
      // 상태가 그대로: 숫자가 멈추는 순간.
      (haptic, hapticAt) = (_Haptic.selection, kcal.end);
    } else if (reaches) {
      // 달성이 됨: 깃발이 꽂히는 순간.
      (haptic, hapticAt) = (_Haptic.success, flagPlanted);
    } else if (to.state != FlameState.over &&
        _rank(to.state) > _rank(before.state)) {
      // 상태가 올라감: 몸이 다 커진 순간.
      (haptic, hapticAt) = (
        _Haptic.light,
        AppMotion.mascotStart + AppMotion.mascotMorph,
      );
    } else {
      // 넘음이 됨(또는 내려감): 없음.
      (haptic, hapticAt) = (null, Duration.zero);
    }

    var total = kcal.end;
    for (final end in [
      ...macros.map((s) => s.end),
      mascot.end,
      if (swapsBubble) bubble.end,
      if (changesWeek) week.end,
    ]) {
      if (end > total) total = end;
    }
    return _Plan(
      full: true,
      total: total,
      kcal: kcal,
      macros: macros,
      morph: morph,
      mascot: mascot,
      swapsBubble: swapsBubble,
      bubble: bubble,
      changesWeek: changesWeek,
      week: week,
      haptic: haptic,
      hapticAt: hapticAt,
    );
  }

  final bool full;
  final Duration total;
  final _Span kcal;
  final List<_Span> macros;
  final FlameMascotMorph? morph;
  final _Span mascot;
  final bool swapsBubble;
  final _Span bubble;
  final bool changesWeek;
  final _Span week;
  final _Haptic? haptic;
  final Duration hapticAt;

  static int _rank(FlameState s) => switch (s) {
    FlameState.beforeRecord || FlameState.missedYesterday => 0,
    FlameState.started => 1,
    FlameState.growing => 2,
    FlameState.reached => 3,
    FlameState.over => 4,
  };
}

/// 연출 한 번에 한 번, 세기만 다르다.
enum _Haptic {
  /// 상태가 그대로인 기록.
  selection,

  /// 상태가 올라감(달성 제외).
  light,

  /// 달성이 됨.
  success;

  void play() => unawaited(switch (this) {
    _Haptic.selection => HapticFeedback.selectionClick(),
    _Haptic.light => HapticFeedback.lightImpact(),
    _Haptic.success => HapticFeedback.successNotification(),
  });
}
