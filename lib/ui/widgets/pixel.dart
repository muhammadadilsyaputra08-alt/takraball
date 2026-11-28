import 'dart:ui' as ui;

import 'package:flame/flame.dart';
import 'package:flutter/material.dart';

/// Cache gambar UI (sprite sheet) agar tidak dimuat berulang.
class UiImages {
  static final Map<String, ui.Image> _c = {};

  static Future<ui.Image> get(String path) async {
    final c = _c[path];
    if (c != null) return c;
    final img = await Flame.images.load(path);
    _c[path] = img;
    return img;
  }

  static Future<void> preload() async {
    const files = [
      'ui/ui_icons.png',
      'ui/ui_ult_button.png',
      'ui/ui_counter_button.png',
      'ui/ui_pause_button.png',
      'ui/ui_button_primary_9slice.png',
      'ui/ui_button_secondary_9slice.png',
      'ui/ui_panel_9slice.png',
    ];
    for (final f in files) {
      await get('takraball/$f');
    }
  }
}

final Paint _px = Paint()
  ..filterQuality = FilterQuality.none
  ..isAntiAlias = false;

/// Menggambar satu sel dari sprite sheet horizontal.
class SpriteCell extends StatelessWidget {
  const SpriteCell({
    super.key,
    required this.asset,
    required this.cellW,
    required this.cellH,
    required this.index,
    required this.width,
    required this.height,
  });
  final String asset; // contoh: takraball/ui/ui_icons.png
  final double cellW;
  final double cellH;
  final int index;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ui.Image>(
      future: UiImages.get(asset),
      builder: (context, snap) {
        if (!snap.hasData) return SizedBox(width: width, height: height);
        return CustomPaint(
          size: Size(width, height),
          painter: _CellPainter(snap.data!, cellW, cellH, index),
        );
      },
    );
  }
}

class _CellPainter extends CustomPainter {
  _CellPainter(this.img, this.cw, this.ch, this.i);
  final ui.Image img;
  final double cw, ch;
  final int i;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(img, Rect.fromLTWH(i * cw, 0, cw, ch),
        Rect.fromLTWH(0, 0, size.width, size.height), _px);
  }

  @override
  bool shouldRepaint(covariant _CellPainter old) => old.i != i || old.img != img;
}

/// 9-slice dari sel pada sheet (cell kiri-kanan [index]).
class NinePatch extends StatelessWidget {
  const NinePatch({
    super.key,
    required this.asset,
    required this.cellW,
    required this.cellH,
    required this.inset,
    required this.child,
    this.index = 0,
    this.scale = 3,
    this.padding = EdgeInsets.zero,
  });
  final String asset;
  final double cellW;
  final double cellH;
  final double inset;
  final int index;
  final double scale;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ui.Image>(
      future: UiImages.get(asset),
      builder: (context, snap) {
        final img = snap.data;
        return CustomPaint(
          painter: img == null
              ? null
              : _NinePainter(img, cellW, cellH, inset, index, scale),
          child: Padding(padding: padding, child: child),
        );
      },
    );
  }
}

class _NinePainter extends CustomPainter {
  _NinePainter(this.img, this.cw, this.ch, this.inset, this.index, this.scale);
  final ui.Image img;
  final double cw, ch, inset, scale;
  final int index;

  @override
  void paint(Canvas canvas, Size size) {
    final ox = index * cw;
    final i = inset;
    final d = inset * scale;
    final xs = [ox, ox + i, ox + cw - i, ox + cw];
    final ys = [0.0, i, ch - i, ch];
    final dx = [0.0, d, size.width - d, size.width];
    final dy = [0.0, d, size.height - d, size.height];
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 3; c++) {
        canvas.drawImageRect(
          img,
          Rect.fromLTRB(xs[c], ys[r], xs[c + 1], ys[r + 1]),
          Rect.fromLTRB(dx[c], dy[r], dx[c + 1], dy[r + 1]),
          _px,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NinePainter old) =>
      old.index != index || old.img != img || old.scale != scale;
}

const int kIconPower = 0, kIconSpeed = 1, kIconJump = 2, kIconControl = 3;
const int kIconSkill = 4, kIconCoin = 5, kIconToken = 6, kIconLock = 7, kIconCheck = 8;

class Icon16 extends StatelessWidget {
  const Icon16(this.index, {super.key, this.size = 24});
  final int index;
  final double size;
  @override
  Widget build(BuildContext context) => SpriteCell(
        asset: 'takraball/ui/ui_icons.png',
        cellW: 16,
        cellH: 16,
        index: index,
        width: size,
        height: size,
      );
}

/// Tombol pixel (primary = oranye, secondary = biru).
class PixelButton extends StatefulWidget {
  const PixelButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = true,
    this.enabled = true,
    this.width = 220,
    this.height = 56,
  });
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool enabled;
  final double width;
  final double height;

  @override
  State<PixelButton> createState() => _PixelButtonState();
}

class _PixelButtonState extends State<PixelButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final idx = !widget.enabled ? 2 : (_down ? 1 : 0);
    return GestureDetector(
      onTapDown: widget.enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.enabled ? widget.onTap : null,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: NinePatch(
          asset: widget.primary
              ? 'takraball/ui/ui_button_primary_9slice.png'
              : 'takraball/ui/ui_button_secondary_9slice.png',
          cellW: 48,
          cellH: 24,
          inset: 4,
          index: idx,
          scale: 3,
          child: Center(
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 16,
                fontFamily: 'monospace',
                shadows: [Shadow(color: Color(0xFF16122B), offset: Offset(1.5, 1.5))],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PanelBox extends StatelessWidget {
  const PanelBox({super.key, required this.child, this.padding = const EdgeInsets.all(18)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => NinePatch(
        asset: 'takraball/ui/ui_panel_9slice.png',
        cellW: 48,
        cellH: 48,
        inset: 5,
        scale: 3,
        padding: padding,
        child: child,
      );
}

const Color kBg = Color(0xFF16122B);
const Color kGold = Color(0xFFFFD54A);

TextStyle titleStyle([double size = 28]) => TextStyle(
      color: kGold,
      fontWeight: FontWeight.w900,
      fontSize: size,
      fontFamily: 'monospace',
      shadows: const [Shadow(color: Color(0xFF16122B), offset: Offset(2, 2))],
    );

const TextStyle bodyStyle = TextStyle(
  color: Color(0xFFF4EFE6),
  fontSize: 14,
  fontFamily: 'monospace',
  fontWeight: FontWeight.w600,
);

/// Portrait karakter 96x96.
class Portrait extends StatelessWidget {
  const Portrait(this.charId, {super.key, this.size = 96, this.dim = false});
  final String charId;
  final double size;
  final bool dim;
  @override
  Widget build(BuildContext context) {
    final img = Image.asset(
      'assets/images/takraball/characters/$charId/${charId}_portrait.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.none,
      fit: BoxFit.contain,
    );
    if (!dim) return img;
    return ColorFiltered(
      colorFilter: const ColorFilter.mode(Color(0xAA16122B), BlendMode.srcATop),
      child: img,
    );
  }
}
