import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, rootBundle;

import '../app/brand.dart';
import '../app/store.dart';
import '../app/theme.dart';

/// Desk breaks. A countdown nags you to stand up, then walks one break
/// through step by step — nothing else is on screen while it runs.
class ProductApp extends StatefulWidget {
  const ProductApp({super.key});

  @override
  State<ProductApp> createState() => _ProductAppState();
}

class _Break {
  final String id;
  final String name;
  final String focus;
  final List<String> steps;
  const _Break(this.id, this.name, this.focus, this.steps);

  static _Break? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty) return null;
    if (name is! String || name.isEmpty) return null;
    final rawSteps = raw['steps'];
    if (rawSteps is! List) return null;
    final steps = <String>[];
    for (final s in rawSteps) {
      if (s is String && s.isNotEmpty) steps.add(s);
    }
    if (steps.isEmpty) return null;
    final focus = raw['focus'];
    return _Break(id, name, focus is String ? focus : '', steps);
  }
}

class _ProductAppState extends State<ProductApp> {
  static const _kDone = 'ps_done';
  static const _kInterval = 'ps_interval';

  List<_Break> _breaks = const [];
  bool _loading = true;
  int _done = 0;
  int _intervalMinutes = 45;

  Timer? _ticker;
  int _secondsLeft = 0;

  _Break? _active;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    var breaks = <_Break>[];
    try {
      final raw = await rootBundle.loadString('assets/json/content.json');
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['breaks'] is List) {
        for (final b in decoded['breaks'] as List) {
          final parsed = _Break.tryParse(b);
          if (parsed != null) breaks.add(parsed);
        }
      }
    } catch (_) {
      breaks = <_Break>[];
    }
    final done = await Store.getInt(_kDone);
    final interval = await Store.getInt(_kInterval, fallback: 45);
    if (!mounted) return;
    setState(() {
      _breaks = breaks;
      _done = done;
      _intervalMinutes = interval.clamp(10, 120);
      _secondsLeft = _intervalMinutes * 60;
      _loading = false;
    });
  }

  bool get _running => _ticker != null;

  void _startTimer() {
    _ticker?.cancel();
    setState(() => _secondsLeft = _intervalMinutes * 60);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_secondsLeft > 1) {
          _secondsLeft--;
          return;
        }
        _secondsLeft = 0;
      });
      if (_secondsLeft == 0) {
        _ticker?.cancel();
        _ticker = null;
        HapticFeedback.heavyImpact();
        setState(() {});
      }
    });
    setState(() {});
  }

  void _stopTimer() {
    _ticker?.cancel();
    _ticker = null;
    setState(() => _secondsLeft = _intervalMinutes * 60);
  }

  void _adjust(int delta) {
    if (_running) return;
    setState(() {
      _intervalMinutes = (_intervalMinutes + delta).clamp(10, 120);
      _secondsLeft = _intervalMinutes * 60;
    });
    Store.setInt(_kInterval, _intervalMinutes);
  }

  Future<void> _finish(_Break b) async {
    final done = _done + 1;
    await Store.setInt(_kDone, done);
    if (!mounted) return;
    setState(() {
      _done = done;
      _active = null;
      _step = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: cBg,
        body: Center(child: CircularProgressIndicator(color: cAccent)),
      );
    }
    if (_breaks.isEmpty) {
      return Scaffold(
        backgroundColor: cBg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Text(
              'Break pack unavailable.',
              textAlign: TextAlign.center,
              style: AppTheme.text(15, color: AppTheme.textSecondary),
            ),
          ),
        ),
      );
    }
    final active = _active;
    return active == null ? _buildHome() : _buildStepper(active);
  }

  String _clock(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  Widget _buildHome() {
    final due = _secondsLeft == 0 && !_running;

    return Scaffold(
      backgroundColor: cBg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          children: [
            Text(kProductTitle, style: AppTheme.display(26)),
            const SizedBox(height: 2),
            Text(
              kProductTagline,
              style: AppTheme.text(13.5, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(22),
              decoration: AppTheme.panel(accented: due, outlined: true),
              child: Column(
                children: [
                  Text(
                    due ? 'TIME TO MOVE' : 'NEXT BREAK IN',
                    style: AppTheme.text(
                      12,
                      color: due ? cCorrect : AppTheme.textMuted,
                      weight: FontWeight.w700,
                      spacing: 1.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _clock(_secondsLeft),
                    style: TextStyle(
                      fontFamily: kDisplayFont,
                      fontSize: 56,
                      height: 1.0,
                      color: due ? cCorrect : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: _running ? null : () => _adjust(-5),
                        icon: const Icon(Icons.remove_rounded),
                        color: cAlt,
                      ),
                      // Flexible: на узком экране подпись между двумя
                      // кнопками иначе выдавливает строку за край
                      Flexible(
                        child: Text(
                          'every $_intervalMinutes min',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.text(
                            13.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _running ? null : () => _adjust(5),
                        icon: const Icon(Icons.add_rounded),
                        color: cAlt,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _running ? _stopTimer : _startTimer,
                      child: Text(_running ? 'Stop timer' : 'Start timer'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'PICK A BREAK',
              style: AppTheme.text(
                11.5,
                color: AppTheme.textMuted,
                weight: FontWeight.w700,
                spacing: 1.8,
              ),
            ),
            const SizedBox(height: 10),
            for (final b in _breaks) _breakRow(b),
            const SizedBox(height: 8),
            Text(
              '$_done break${_done == 1 ? '' : 's'} completed',
              style: AppTheme.text(13, color: cAlt, weight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _breakRow(_Break b) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() {
            _active = b;
            _step = 0;
          }),
          borderRadius: AppTheme.radius,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.panel(),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        b.name,
                        style: AppTheme.text(
                          16,
                          weight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      if (b.focus.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          b.focus,
                          style: AppTheme.text(
                            13,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  '${b.steps.length}',
                  style: AppTheme.text(
                    13,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: cAlt, size: 22),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepper(_Break b) {
    final isLast = _step >= b.steps.length - 1;

    return Scaffold(
      backgroundColor: cBg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => setState(() => _active = null),
                    icon: const Icon(Icons.close_rounded),
                    color: AppTheme.textSecondary,
                  ),
                  Expanded(
                    child: Text(
                      b.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.text(
                        15,
                        weight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '${_step + 1}/${b.steps.length}',
                    style: AppTheme.text(13, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Row(
                children: [
                  for (var i = 0; i < b.steps.length; i++)
                    Expanded(
                      child: Container(
                        height: 5,
                        margin: EdgeInsets.only(
                          right: i == b.steps.length - 1 ? 0 : 5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          color: i <= _step ? cAccent : AppTheme.border,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Text(
                    b.steps[_step],
                    textAlign: TextAlign.center,
                    style: AppTheme.text(
                      21,
                      color: AppTheme.textPrimary,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: Row(
                children: [
                  if (_step > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _step--),
                        child: const Text('Back'),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () =>
                          isLast ? _finish(b) : setState(() => _step++),
                      child: Text(isLast ? 'Done' : 'Next'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
