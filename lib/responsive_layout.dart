import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

enum LunaLayout { phone, tablet, desktop }

/// Choose touch layout from logical viewport dimensions, not device pixels.
/// Desktop stays a desktop on a narrow window but uses compact controls.
class LunaLayoutSpec {
  const LunaLayoutSpec(this.kind, this.size);
  final LunaLayout kind;
  final Size size;
  factory LunaLayoutSpec.resolve(Size size, TargetPlatform platform) {
    final desktop = platform == TargetPlatform.windows ||
        platform == TargetPlatform.linux || platform == TargetPlatform.macOS;
    return LunaLayoutSpec(desktop ? LunaLayout.desktop :
        size.shortestSide >= 600 ? LunaLayout.tablet : LunaLayout.phone, size);
  }
  static LunaLayoutSpec of(BuildContext context) =>
      LunaLayoutSpec.resolve(MediaQuery.sizeOf(context), defaultTargetPlatform);
  bool get wide => kind != LunaLayout.phone && size.width >= (kind == LunaLayout.tablet ? 720 : 760);
  // Header architecture is independent of the width-dependent tool layout.
  // All touch layouts keep their existing full-bleed mobile header.
  bool get separateEditorHeader => kind == LunaLayout.desktop;
  bool get wideLibrary => kind != LunaLayout.phone && size.width >= 700;
  double get libraryInset => wideLibrary ? (kind == LunaLayout.tablet ? 24 : 20) : 14;
  double get libraryGap => wideLibrary ? 16 : 12;
  double get coverExtent => wideLibrary ? (kind == LunaLayout.tablet ? 224 : 205) : 205;
  double get pageSidebarWidth => (size.width * .25).clamp(220.0, 300.0).toDouble();
}
