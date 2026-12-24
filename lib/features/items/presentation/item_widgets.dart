import 'package:flutter/material.dart';
import '../data/item.dart';

/// Stock, MRP and price. A null field is not shown at all.
class ItemFigures extends StatelessWidget {
  final Item item;
  final bool priceFirst;

  const ItemFigures({super.key, required this.item, this.priceFirst = false});

  @override
  Widget build(BuildContext context) {
    final stock = [
      if (item.stock != null)
        _Figure(
          label: 'Stock',
          value: [
            formatQuantity(item.stock!),
            if (item.unit?.isNotEmpty ?? false) item.unit!,
          ].join(' '),
        ),
    ];
    final prices = [
      if (item.price != null)
        _Figure(label: 'Price', value: formatMoney(item.price!)),
      if (item.mrp != null)
        _Figure(label: 'MRP', value: formatMoney(item.mrp!)),
    ];

    return Wrap(
      spacing: 24,
      runSpacing: 8,
      children: priceFirst ? [...prices, ...stock] : [...stock, ...prices],
    );
  }
}

class _Figure extends StatelessWidget {
  final String label;
  final String value;

  const _Figure({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

/// Code and barcode on one line, skipping whatever is empty.
String itemCodeLine(Item item) => [
  if (item.code.isNotEmpty) item.code,
  if (item.barcode?.isNotEmpty ?? false) item.barcode!,
].join(' · ');

class ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ErrorRetry({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
