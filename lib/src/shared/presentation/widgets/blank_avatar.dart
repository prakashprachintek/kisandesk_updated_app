import 'package:flutter/material.dart';

/// Neutral "no profile picture set" placeholder — a plain grey circle
/// with a generic person icon, instead of a stock photo that could be
/// mistaken for the user's own picture.
class BlankAvatar extends StatelessWidget {
  final double width;
  final double height;

  const BlankAvatar({super.key, this.width = 64, this.height = 64});

  @override
  Widget build(BuildContext context) {
    final smaller = width < height ? width : height;
    // width/height may be double.infinity (fill-parent, e.g. inside a
    // bounded AspectRatio) — the icon still needs a concrete size then.
    final iconSize = smaller.isFinite ? smaller * 0.6 : 48.0;
    return Container(
      width: width,
      height: height,
      color: Colors.grey.shade300,
      alignment: Alignment.center,
      child: Icon(Icons.person, size: iconSize, color: Colors.grey.shade600),
    );
  }
}
