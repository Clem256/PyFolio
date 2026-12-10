import 'dart:math' as math;

/// Échelle (px logiques par point PDF) selon le mode d'ajustement. Port de compute_scale().
double computeScale(String mode, double zoom, double availW, double availH, double totalW, double maxH) {
  if (mode == 'page') {
    return math.min(availW / totalW, availH / maxH) * 0.995;
  }
  if (mode == 'width') {
    return (availW - 18) / totalW;
  }
  return zoom;
}

/// Réduit la résolution de rendu (jamais le zoom affiché) pour rester sous maxPixels.
double limitDpr(double dpr, double scale, double totalW, double maxH, int maxPixels) {
  final pixels = (totalW * scale) * (maxH * scale) * dpr * dpr;
  if (pixels <= maxPixels) return dpr;
  return math.max(0.1, dpr * math.sqrt(maxPixels / pixels));
}

/// Page courante et double page. Les index sont 0-based, comme dans reader_state.py.
class ReaderState {
  ReaderState({required this.pageCount, int page = 0, this.isDouble = false}) {
    this.page = 0;
    this.page = normalize(page);
  }

  final int pageCount;
  bool isDouble;
  late int page;

  int normalize(int p) {
    p = math.max(0, math.min(p, pageCount - 1));
    if (isDouble && p > 0 && p % 2 == 0) p -= 1;
    return p;
  }

  /// Pages affichées : une seule, ou deux en double page (la couverture reste seule).
  List<int> spread() {
    if (isDouble && page > 0 && page + 1 < pageCount) return [page, page + 1];
    return [page];
  }

  void go(int p) => page = normalize(p);

  int nextIndex() => spread().last + 1;
  int prevIndex() => page - 1;
  bool get hasNext => spread().last < pageCount - 1;
  bool get hasPrev => page > 0;
}
