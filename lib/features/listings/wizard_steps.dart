import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_providers.dart';
import '../marketplace/mock_repository.dart';
import '../marketplace/models.dart';
import '../categories/category_catalog.dart';
import 'listing_draft.dart';
import '../../core/localization.dart';

class PhotosStep extends ConsumerWidget {
  const PhotosStep({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(listingDraftProvider);
    final vm = ref.read(listingDraftProvider.notifier);
    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _PhotoChoice(
                      icon: Icons.add_a_photo_outlined,
                      label: context.tr('Take a photo'),
                      onTap: draft.busy ? null : () => vm.pick(true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PhotoChoice(
                      icon: Icons.photo_library_outlined,
                      label: context.tr('Choose from gallery'),
                      onTap: draft.busy ? null : () => vm.pick(false),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (draft.busy)
          const Padding(
            padding: EdgeInsets.all(20),
            child: CircularProgressIndicator(),
          ),
        if (draft.photos.isNotEmpty) ...[
          const SizedBox(height: 18),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: draft.photos.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (_, i) => ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PhotoView(draft.photos[i]),
                  Positioned(
                    right: 1,
                    top: 1,
                    child: IconButton.filled(
                      tooltip: context.tr(
                        'Remove photo {number}',
                        values: {'number': i + 1},
                      ),
                      onPressed: () => vm.removePhoto(i),
                      icon: const Icon(Icons.close, size: 15),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          context.tr(
            '{count}/8 photos · First photo is your cover',
            values: {'count': draft.photos.length},
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (!ref.watch(liveBackendProvider))
          TextButton.icon(
            key: const ValueKey('sample-photo'),
            onPressed: draft.photos.length >= 8 ? null : vm.sample,
            icon: const Icon(Icons.auto_awesome_outlined, size: 18),
            label: const UiText('Try with a sample photo'),
          ),
        const SizedBox(height: 28),
        Card(
          child: ListTile(
            leading: const Icon(Icons.lightbulb_outline, color: Tokens.primary),
            title: const UiText(
              'Better photos, better connections',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            subtitle: const UiText('Use natural light and show the details.'),
          ),
        ),
      ],
    );
  }
}

class _PhotoChoice extends StatelessWidget {
  const _PhotoChoice({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: Container(
      constraints: const BoxConstraints(minHeight: 160),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Tokens.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Tokens.white, size: 30),
          ),
          const SizedBox(height: 16),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    ),
  );
}

class CategoryStep extends ConsumerWidget {
  const CategoryStep({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(listingDraftProvider);
    final vm = ref.read(listingDraftProvider.notifier);
    const categories = CategoryCatalog.categories;
    final category = CategoryCatalog.require(draft.categoryId);
    return Column(
      children: [
        SegmentedButton<ListingKind>(
          segments: const [
            ButtonSegment(
              value: ListingKind.product,
              label: UiText('Sell an item'),
            ),
            ButtonSegment(
              value: ListingKind.service,
              label: UiText('Offer a service'),
            ),
          ],
          selected: {draft.kind},
          onSelectionChanged: (s) => vm.update(kind: s.first),
        ),
        const SizedBox(height: 24),
        DropdownButtonFormField<String>(
          key: ValueKey('category-${draft.categoryId}'),
          initialValue: draft.categoryId,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.tr('Category')),
          items: categories
              .map(
                (c) => DropdownMenuItem(
                  value: c.id,
                  child: UiText(c.name, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) {
            vm.update(categoryId: v);
          },
        ),
        const SizedBox(height: 20),
        DropdownButtonFormField<String>(
          key: ValueKey(
            'subcategory-${draft.categoryId}-${draft.subcategoryId}',
          ),
          initialValue: draft.subcategoryId,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.tr('Subcategory')),
          items: category.subcategories
              .map(
                (s) => DropdownMenuItem(
                  value: s.id,
                  child: UiText(s.name, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (v) => vm.update(subcategoryId: v),
        ),
      ],
    );
  }
}

class DetailsStep extends ConsumerWidget {
  const DetailsStep({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(listingDraftProvider);
    final vm = ref.read(listingDraftProvider.notifier);
    return Column(
      children: [
        TextFormField(
          key: const ValueKey('listing-title'),
          initialValue: d.title,
          onChanged: (v) => vm.update(title: v),
          maxLength: 80,
          decoration: InputDecoration(
            labelText: context.tr('Listing title'),
            hintText: context.tr('What makes it special?'),
          ),
        ),
        const SizedBox(height: 18),
        TextFormField(
          key: const ValueKey('listing-description'),
          initialValue: d.description,
          onChanged: (v) => vm.update(description: v),
          maxLines: 5,
          maxLength: 1500,
          decoration: InputDecoration(
            labelText: context.tr('Description'),
            alignLabelWithHint: true,
            hintText: context.tr(
              'Include details, condition, and what is included.',
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (CategoryCatalog.require(
          d.categoryId,
        ).conditionApplies(d.subcategoryId))
          DropdownButtonFormField<String>(
            key: ValueKey('listing-condition-${d.categoryId}-${d.condition}'),
            initialValue: d.condition,
            decoration: InputDecoration(labelText: context.tr('Condition')),
            items: CategoryCatalog.itemConditions
                .map((c) => DropdownMenuItem(value: c, child: UiText(c)))
                .toList(),
            onChanged: (v) => vm.update(condition: v),
          ),
      ],
    );
  }
}

class PricingStep extends ConsumerWidget {
  const PricingStep({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(listingDraftProvider);
    final vm = ref.read(listingDraftProvider.notifier);
    final isJob = d.subcategoryId == 'jobs-postings';
    final modes = isJob
        ? const [ListingPricingMode.contact, ListingPricingMode.salary]
        : const [
            ListingPricingMode.fixed,
            ListingPricingMode.free,
            ListingPricingMode.contact,
          ];
    final needsAmount =
        d.pricingMode == ListingPricingMode.fixed ||
        d.pricingMode == ListingPricingMode.salary;
    return Column(
      children: [
        DropdownButtonFormField<ListingPricingMode>(
          key: ValueKey('pricing-mode-${d.pricingMode.name}'),
          initialValue: d.pricingMode,
          decoration: InputDecoration(labelText: context.tr('Pricing')),
          items: modes
              .map(
                (mode) => DropdownMenuItem(
                  value: mode,
                  child: UiText(switch (mode) {
                    ListingPricingMode.fixed => 'Fixed price',
                    ListingPricingMode.free => 'Free',
                    ListingPricingMode.contact => 'Contact seller',
                    ListingPricingMode.salary => 'Salary',
                  }),
                ),
              )
              .toList(),
          onChanged: (mode) => vm.update(pricingMode: mode),
        ),
        if (needsAmount) ...[
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('currency-${d.currencyCode}'),
                  initialValue: d.currencyCode,
                  decoration: InputDecoration(
                    labelText: context.tr('Currency'),
                  ),
                  items: const ['USD', 'CDF', 'EUR', 'TRY']
                      .map(
                        (code) =>
                            DropdownMenuItem(value: code, child: Text(code)),
                      )
                      .toList(),
                  onChanged: (value) => vm.update(currencyCode: value),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: TextFormField(
                  key: const ValueKey('listing-price'),
                  initialValue: d.price,
                  onChanged: (value) => vm.update(price: value),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: context.tr(
                      d.pricingMode == ListingPricingMode.salary
                          ? 'Salary amount'
                          : 'Price',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
        if (d.pricingMode == ListingPricingMode.salary) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<SalaryPeriod>(
            key: ValueKey('salary-period-${d.salaryPeriod?.name}'),
            initialValue: d.salaryPeriod,
            decoration: InputDecoration(labelText: context.tr('Salary period')),
            items: SalaryPeriod.values
                .map(
                  (period) => DropdownMenuItem(
                    value: period,
                    child: Text(
                      context.tr(
                        'Per {period}',
                        values: {'period': context.tr(period.name)},
                      ),
                    ),
                  ),
                )
                .toList(),
            onChanged: (period) => vm.update(salaryPeriod: period),
          ),
        ],
        if (d.pricingMode != ListingPricingMode.free) ...[
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const UiText('Price is negotiable'),
            subtitle: const UiText('Buyers can discuss an offer with you.'),
            value: d.negotiable,
            onChanged: (value) => vm.update(negotiable: value),
          ),
        ],
        const SizedBox(height: 18),
        DropdownButtonFormField<String>(
          initialValue: d.area,
          decoration: InputDecoration(
            labelText: context.tr('Neighborhood in Kinshasa'),
          ),
          items: MockMarketplaceRepository.areas
              .map((area) => DropdownMenuItem(value: area, child: Text(area)))
              .toList(),
          onChanged: (v) => vm.update(area: v),
        ),
        const SizedBox(height: 20),
        const ListTile(
          leading: Icon(Icons.lock_outline, color: Tokens.teal),
          title: UiText('Your exact address stays private'),
          subtitle: UiText(
            'Only the selected neighborhood appears on the listing.',
          ),
        ),
      ],
    );
  }
}
