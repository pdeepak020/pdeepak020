import 'dart:math';

import 'models.dart';

/// What the best plan weighs besides the price. The server uses the same
/// numbers for the cart, so a list and a cart give the same advice.
const _extraShopPaise = 1500;
const _minutePaise = 100;
const _ratingPointPaise = 600;

/// A stop at one more shop, when the exact trip isn't known.
const _extraStopMinutes = 5;

/// What to buy at one shop.
class PlanStop {
  const PlanStop({required this.shop, required this.lines});

  final Shop shop;
  final List<MatchedLine> lines;

  int get itemsPaise =>
      lines.fold(0, (total, line) => total + (line.lineTotalPaise ?? 0));
}

/// One complete answer for a list: which shops, which items and what to pay.
class ShoppingPlan {
  const ShoppingPlan({
    required this.stops,
    required this.notFound,
    required this.deliveryPaise,
    required this.shopSharePaise,
    this.etaMinutes,
    int? likelyMinutes,
  }) : likelyMinutes = etaMinutes ?? likelyMinutes ?? 0;

  final List<PlanStop> stops;

  /// Positions in the list of items this plan doesn't have.
  final List<int> notFound;
  final int deliveryPaise;
  final int shopSharePaise;

  /// Null when the time for this mix of shops isn't known.
  final int? etaMinutes;

  /// A rough time, used only to rank plans and never shown.
  final int likelyMinutes;

  int get foundCount =>
      stops.fold(0, (total, stop) => total + stop.lines.length);

  int get itemsPaise => stops.fold(0, (total, stop) => total + stop.itemsPaise);

  int get totalPaise => itemsPaise + deliveryPaise;

  double get distanceKm =>
      stops.fold(0, (total, stop) => total + stop.shop.distanceKm);

  /// The average stars. A shop without reviews counts as a usual one.
  double get rating =>
      stops.fold<double>(
        0,
        (total, stop) => total + (stop.shop.rating > 0 ? stop.shop.rating : 4),
      ) /
      stops.length;

  /// The same items at the prices printed on the packs.
  int get mrpPaise => lines.fold(
    0,
    (total, line) =>
        total + (line.product!.mrpPaise * (line.productQuantity ?? 0)).round(),
  );

  Iterable<MatchedLine> get lines => stops.expand((stop) => stop.lines);

  /// Items for which the app chose the brand customers like most.
  int get bestBrandCount =>
      lines.where((line) => line.brandPick == 'best').length;

  int get otherBrandCount =>
      lines.where((line) => line.brandPick == 'other').length;

  Set<int> get _productIds => {for (final line in lines) line.product!.id};

  // A product belongs to one shop, so the same products mean the same shops.
  bool isSameAs(ShoppingPlan other) =>
      foundCount == other.foundCount &&
      _productIds.containsAll(other._productIds) &&
      other._productIds.containsAll(_productIds);

  int compareTo(ShoppingPlan other) {
    int cost(ShoppingPlan plan) =>
        plan.totalPaise +
        plan.lines.fold<int>(0, (sum, line) => sum + line.brandGapPaise) +
        _extraShopPaise * (plan.stops.length - 1) +
        _minutePaise * plan.likelyMinutes +
        (_ratingPointPaise * (5 - plan.rating)).round();
    for (final order in [
      other.foundCount.compareTo(foundCount),
      cost(this).compareTo(cost(other)),
      stops.length.compareTo(other.stops.length),
      distanceKm.compareTo(other.distanceKm),
    ]) {
      if (order != 0) return order;
    }
    return stops.first.shop.id.compareTo(other.stops.first.shop.id);
  }
}

/// Buys all it can at [base], then adds as few other shops as possible.
ShoppingPlan planFrom(ShopMatch base, List<ShopMatch> shops) {
  // Every shop's lines follow the order of the customer's list.
  final missing = [
    for (final (index, line) in base.lines.indexed)
      if (line.product == null) index,
  ];
  final used = [base];
  final stops = [
    PlanStop(
      shop: base.shop,
      lines: base.lines.where((line) => line.product != null).toList(),
    ),
  ];
  while (missing.isNotEmpty) {
    PlanStop? best;
    ShopMatch? bestMatch;
    for (final match in shops) {
      final stop = PlanStop(
        shop: match.shop,
        lines: [
          for (final index in missing)
            if (match.lines[index].product != null) match.lines[index],
        ],
      );
      if (stop.lines.isEmpty) continue;
      if (best == null || _coversMore(stop, best)) {
        best = stop;
        bestMatch = match;
      }
    }
    if (best == null || bestMatch == null) break;
    stops.add(best);
    used.add(bestMatch);
    final lines = bestMatch.lines;
    missing.removeWhere((index) => lines[index].product != null);
  }
  return ShoppingPlan(
    stops: stops,
    notFound: missing,
    deliveryPaise: used.fold(0, (sum, match) => sum + match.deliveryFeePaise),
    shopSharePaise: used.fold(
      0,
      (sum, match) => sum + match.shopContributionPaise,
    ),
    etaMinutes: used.length == 1 && base.etaMinutes > 0
        ? base.etaMinutes
        : null,
    likelyMinutes:
        used.map((match) => match.etaMinutes).reduce(max) +
        _extraStopMinutes * (used.length - 1),
  );
}

bool _coversMore(PlanStop option, PlanStop current) {
  if (option.lines.length != current.lines.length) {
    return option.lines.length > current.lines.length;
  }
  int cost(PlanStop stop) => stop.lines.fold(
    stop.itemsPaise,
    (total, line) => total + line.brandGapPaise,
  );
  if (cost(option) != cost(current)) return cost(option) < cost(current);
  return option.shop.distanceKm < current.shop.distanceKm;
}

/// Each shop on its own, for customers who want only one shop.
List<ShoppingPlan> singleShopPlans(ShopComparisonResult comparison) =>
    [for (final match in comparison.comparisons) planFrom(match, const [])]
      ..sort((a, b) => a.compareTo(b));

/// Compares every shop and mix of shops: most items first, then the lowest
/// price for the whole list. The first plan is the one to show.
List<ShoppingPlan> rankPlans(ShopComparisonResult comparison) {
  final shops = comparison.comparisons;
  if (shops.isEmpty) return const [];
  return [
    for (final match in shops) planFrom(match, shops),
    for (final split in [?comparison.bestBrandSplit, ?comparison.cheapestSplit])
      if (split.shops.isNotEmpty)
        ShoppingPlan(
          stops: [
            for (final shop in split.shops)
              PlanStop(shop: shop.shop, lines: shop.lines),
          ],
          notFound: [
            for (final (index, line) in shops.first.lines.indexed)
              if (split.missingItems.contains(line.requestedName)) index,
          ],
          deliveryPaise: split.deliveryFeePaise,
          shopSharePaise: split.shopContributionPaise,
          etaMinutes: split.etaMinutes > 0 ? split.etaMinutes : null,
        ),
  ]..sort((a, b) => a.compareTo(b));
}

/// The best plan first, then the cheapest, the fastest and the best single
/// shops when they are different. Each comes with its deal tags.
List<(List<String>, ShoppingPlan)> planChoices(
  ShopComparisonResult comparison,
) {
  final plans = rankPlans(comparison);
  final best = plans.firstOrNull;
  if (best == null) return const [];
  final singles = singleShopPlans(comparison);
  final complete = plans.where((plan) => plan.foundCount == best.foundCount);
  final cheapest = complete.reduce(
    (a, b) => b.totalPaise < a.totalPaise ? b : a,
  );
  final timed = complete.where((plan) => plan.etaMinutes != null);
  final fastest = timed.isEmpty
      ? null
      : timed.reduce((a, b) => b.etaMinutes! < a.etaMinutes! ? b : a);
  final choices = <ShoppingPlan>[];
  // Another way to buy is shown only when the difference is worth reading about.
  final savesMoney = best.totalPaise - cheapest.totalPaise >= 1000;
  final savesTime =
      fastest != null &&
      (best.etaMinutes == null || best.etaMinutes! - fastest.etaMinutes! >= 3);
  for (final plan in [
    best,
    if (savesMoney) cheapest,
    if (savesTime) fastest,
    if (best.stops.length > 1) ...singles.take(1),
  ]) {
    if (!choices.any((row) => row.isSameAs(plan))) choices.add(plan);
  }
  return [
    for (final plan in choices)
      (
        [
          if (identical(plan, best)) 'best',
          if (choices.length > 1 &&
              plan.foundCount == best.foundCount &&
              plan.totalPaise == cheapest.totalPaise)
            'cheapest',
          if (choices.length > 1 &&
              plan.foundCount == best.foundCount &&
              plan.etaMinutes != null &&
              plan.etaMinutes == fastest?.etaMinutes)
            'fastest',
          if (plan.stops.length == 1) 'one_shop',
        ],
        plan,
      ),
  ];
}
