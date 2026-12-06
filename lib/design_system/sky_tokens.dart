import 'package:flutter/material.dart';

abstract final class SkyTokens {
  static const accent = Color(0xff0ea5e9);
  static const mist = Color(0xffe5f2ff);
  static const darkSurface = Color(0xff0f1418);
  static const lightSurface = Color(0xfff6faff);
  static const white = Color(0xffffffff);
  static const page = EdgeInsets.fromLTRB(16, 16, 16, 24);
  static const card = 20.0;
  static const field = 16.0;
  static const pill = 999.0;
  static const blur = 16.0;
  static const transition = Duration(milliseconds: 120);
  static const displayFont = 'Wix Madefor Display';
  static const bodyFont = 'Instrument Sans';
  static const monoFont = 'Red Hat Mono';

  static bool dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
  static Color success(BuildContext context) =>
      dark(context) ? const Color(0xff4ade80) : const Color(0xff12853d);
  static Color glass(BuildContext context) =>
      dark(context) ? const Color(0xff1b2024) : white;
  static Color edge(BuildContext context) =>
      dark(context) ? const Color(0xff3e4850) : const Color(0xffbec8d2);
}
