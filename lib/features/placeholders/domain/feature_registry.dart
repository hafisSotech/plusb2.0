import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class FeatureDefinition {
  final String key;
  final String title;
  final String shortLabel;
  final String description;
  final IconData icon;
  final bool isTile;

  const FeatureDefinition({
    required this.key,
    required this.title,
    required this.shortLabel,
    required this.description,
    required this.icon,
    this.isTile = false,
  });
}

class FeatureRegistry {
  static const Map<String, FeatureDefinition> _items = {
    // Modules
    'dashboard': FeatureDefinition(
      key: 'dashboard',
      title: 'Owner dashboard',
      shortLabel: 'Dashboard',
      description: 'Key business figures and daily summary.',
      icon: LucideIcons.layoutDashboard,
    ),
    'stock_lookup': FeatureDefinition(
      key: 'stock_lookup',
      title: 'Stock lookup',
      shortLabel: 'Stock',
      description: 'Search item quantities across godowns and branches.',
      icon: LucideIcons.package,
    ),
    'price_lookup': FeatureDefinition(
      key: 'price_lookup',
      title: 'Price lookup',
      shortLabel: 'Prices',
      description: 'Check retail, wholesale, and special item rates.',
      icon: LucideIcons.tag,
    ),
    'party_ledger': FeatureDefinition(
      key: 'party_ledger',
      title: 'Party ledger',
      shortLabel: 'Ledger',
      description: 'Review customer and supplier balances and statements.',
      icon: LucideIcons.bookOpen,
    ),
    'collections': FeatureDefinition(
      key: 'collections',
      title: 'Collections and receipts',
      shortLabel: 'Collections',
      description: 'Track cash, UPI, and cheque receipts.',
      icon: LucideIcons.wallet,
    ),
    'sales_orders': FeatureDefinition(
      key: 'sales_orders',
      title: 'Field sales orders',
      shortLabel: 'Orders',
      description: 'View and create customer orders from the field.',
      icon: LucideIcons.shoppingCart,
    ),
    'counter_invoice': FeatureDefinition(
      key: 'counter_invoice',
      title: 'Counter invoice',
      shortLabel: 'Invoice',
      description: 'Quick counter billing and invoice lookup.',
      icon: LucideIcons.receipt,
    ),
    'approvals': FeatureDefinition(
      key: 'approvals',
      title: 'Approvals',
      shortLabel: 'Approvals',
      description: 'Review pending vouchers, discounts, and requests.',
      icon: LucideIcons.check,
    ),

    // Tiles
    'tile_sales_today': FeatureDefinition(
      key: 'tile_sales_today',
      title: "Today's sales",
      shortLabel: 'Sales',
      description: 'Total sales recorded today.',
      icon: LucideIcons.trendingUp,
      isTile: true,
    ),
    'tile_receivables': FeatureDefinition(
      key: 'tile_receivables',
      title: 'Receivables',
      shortLabel: 'Receivables',
      description: 'Total pending customer balances.',
      icon: LucideIcons.clock,
      isTile: true,
    ),
    'tile_cash_bank': FeatureDefinition(
      key: 'tile_cash_bank',
      title: 'Cash and bank',
      shortLabel: 'Cash & bank',
      description: 'Available cash and bank balances.',
      icon: LucideIcons.landmark,
      isTile: true,
    ),
    'tile_low_stock': FeatureDefinition(
      key: 'tile_low_stock',
      title: 'Low stock',
      shortLabel: 'Low stock',
      description: 'Items below reorder level.',
      icon: LucideIcons.bell,
      isTile: true,
    ),
  };

  /// Returns null for unknown keys so the app safely ignores them.
  static FeatureDefinition? lookup(String key) => _items[key];

  static List<FeatureDefinition> resolveModules(List<String> keys) {
    final result = <FeatureDefinition>[];
    for (final key in keys) {
      final def = _items[key];
      if (def != null && !def.isTile) {
        result.add(def);
      }
    }
    return result;
  }

  static List<FeatureDefinition> resolveTiles(List<String> keys) {
    final result = <FeatureDefinition>[];
    for (final key in keys) {
      final def = _items[key];
      if (def != null && def.isTile) {
        result.add(def);
      }
    }
    return result;
  }
}
