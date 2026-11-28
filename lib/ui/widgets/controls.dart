import 'package:flutter/material.dart';

import '../../game/controllers.dart';

/// Joystick horizontal (PRD §7: pilihan joystick atau D-Pad).
class JoystickPad extends StatefulWidget {
  const JoystickPad({super.key, required this.input, this.size = 150});
  final PlayerInput input;
  final double size;
  @override
  State<JoystickPad> createState() => _JoystickState();
}

class _JoystickState extends State<JoystickPad> {
  double _knob = 0; // -1..1

  void _upd(Offset p) {
    final r = widget.size / 2;
    final v = ((p.dx - r) / r).clamp(-1.0, 1.0);
    widget.input.holdLeft = v < -0.25;
    widget.input.holdRight = v > 0.25;
    setState(() => _knob = v);
  }

  void _end() {
    widget.input.holdLeft = false;
    widget.input.holdRight = false;
    setState(() => _knob = 0);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _upd(e.localPosition),
      onPointerMove: (e) => _upd(e.localPosition),
      onPointerUp: (_) => _end(),
      onPointerCancel: (_) => _end(),
      child: SizedBox(
        width: s,
        height: s * 0.6,
        child: Stack(alignment: Alignment.center, children: [
          Container(
            width: s,
            height: s * 0.6,
            decoration: BoxDecoration(
              color: Colors.black38,
              borderRadius: BorderRadius.circular(s),
              border: Border.all(color: Colors.white70, width: 2),
            ),
            alignment: Alignment.center,
            child: const Text('◀        ▶',
                style: TextStyle(color: Colors.white54, fontWeight: FontWeight.w900)),
          ),
          Transform.translate(
            offset: Offset(_knob * s * 0.32, 0),
            child: Container(
              width: s * 0.38,
              height: s * 0.38,
              decoration: BoxDecoration(
                color: const Color(0xFFFFD54A),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.black87, width: 2),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Btn extends StatefulWidget {
  const _Btn(this.label, this.w, this.h, this.onDown, [this.onUp, this.color]);
  final String label;
  final double w, h;
  final VoidCallback onDown;
  final VoidCallback? onUp;
  final Color? color;
  @override
  State<_Btn> createState() => _BtnState();
}

class _BtnState extends State<_Btn> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        widget.onDown();
        setState(() => down = true);
      },
      onPointerUp: (_) {
        widget.onUp?.call();
        setState(() => down = false);
      },
      onPointerCancel: (_) {
        widget.onUp?.call();
        setState(() => down = false);
      },
      child: Container(
        width: widget.w,
        height: widget.h,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: down ? Colors.white24 : (widget.color ?? const Color(0xAA2B2660)),
          border: Border.all(color: Colors.white70, width: 2),
        ),
        alignment: Alignment.center,
        child: Text(widget.label,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
      ),
    );
  }
}

/// Kontrol 2 pemain pada satu layar (Friendly lokal): P1 kiri, P2 kanan.
class TwoPlayerPad extends StatelessWidget {
  const TwoPlayerPad({super.key, required this.p1, required this.p2});
  final PlayerInput p1;
  final PlayerInput p2;

  Widget _cluster(PlayerInput i, double w, Color c) {
    final h = w * 1.1;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _Btn('◀', w, h, () => i.holdLeft = true, () => i.holdLeft = false),
      _Btn('▶', w, h, () => i.holdRight = true, () => i.holdRight = false),
      _Btn('JUMP', w, h, i.pressJump),
      _Btn('KICK', w, h, i.pressKick, null, c),
      _Btn('ULT', w, h, i.pressUlt),
      _Btn('CTR', w, h, i.pressCounter),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (ctx, c) {
      final w = ((c.maxWidth / 2 - 60) / 6 - 4).clamp(36.0, 64.0);
      return Stack(children: [
        Positioned(left: 8, bottom: 12, child: _cluster(p1, w, const Color(0xCCB8541A))),
        Positioned(right: 8, bottom: 12, child: _cluster(p2, w, const Color(0xCC1A6FB8))),
      ]);
    });
  }
}
