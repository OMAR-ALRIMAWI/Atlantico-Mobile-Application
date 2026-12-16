import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_providers.dart';
import 'listing_draft.dart';
import 'wizard_steps.dart';
import '../../core/localization.dart';

class ListingWizardScreen extends ConsumerStatefulWidget {
  const ListingWizardScreen({super.key, this.id});
  final String? id;
  @override
  ConsumerState<ListingWizardScreen> createState() =>
      _ListingWizardScreenState();
}

class _ListingWizardScreenState extends ConsumerState<ListingWizardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(listingDraftProvider.notifier).startById(widget.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(listingDraftProvider);
    final vm = ref.read(listingDraftProvider.notifier);
    final live = ref.watch(liveBackendProvider);
    const names = [
      'Add photos',
      'Choose a category',
      'Tell us about it',
      'Price & location',
      'Ready to publish',
    ];
    return PopScope(
      canPop: draft.step == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && draft.step > 0) vm.goTo(draft.step - 1);
      },
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: context.tr('Previous step'),
                  onPressed: () {
                    if (draft.step > 0) {
                      vm.goTo(draft.step - 1);
                    } else {
                      context.go('/home');
                    }
                  },
                  icon: const Icon(Icons.arrow_back),
                ),
                Expanded(
                  child: UiText(
                    widget.id == null ? 'Post a listing' : 'Edit listing',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: (draft.step + 1) / 5,
                        strokeWidth: 3,
                        backgroundColor: Theme.of(context).dividerColor,
                      ),
                      Text(
                        '${draft.step + 1}/5',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: PageBody(
              children: [
                if (draft.loading) ...[
                  const SizedBox(height: 100),
                  const Center(child: CircularProgressIndicator()),
                  const SizedBox(height: 16),
                  const Center(child: UiText('Loading your listing…')),
                ] else if (draft.editId != null &&
                    draft.title.isEmpty &&
                    draft.error != null) ...[
                  const SizedBox(height: 80),
                  Text(
                    context.tr(draft.error!),
                    key: const ValueKey('wizard-load-error'),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => vm.startById(widget.id),
                    child: const UiText('Retry'),
                  ),
                ] else ...[
                  UiText(
                    names[draft.step],
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 10),
                  UiText(
                    draft.step == 0
                        ? 'A great photo makes a great first impression.'
                        : draft.step == 4
                        ? live
                              ? 'Check the details. Publication starts only after every photo is ready.'
                              : 'Check the details. Your listing will be visible in this demo.'
                        : 'A few details help the right people find you.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 26),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: KeyedSubtree(
                      key: ValueKey(draft.step),
                      child: switch (draft.step) {
                        0 => const PhotosStep(),
                        1 => const CategoryStep(),
                        2 => const DetailsStep(),
                        3 => const PricingStep(),
                        _ => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ListingArt(
                              vm.preview(),
                              height: 220,
                              loadRemote: false,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              draft.title,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            Text(
                              '${vm.preview().priceLabelFor(context.tr)}${draft.negotiable ? ' · ${context.tr('Negotiable')}' : ''}',
                              style: const TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w800,
                                color: Tokens.primary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '${draft.category} / ${draft.subcategory}\n${draft.area}, Kinshasa · ${draft.condition}',
                            ),
                            const SizedBox(height: 12),
                            Text(draft.description),
                            TextButton.icon(
                              onPressed: () => vm.goTo(2),
                              icon: const Icon(Icons.edit_outlined),
                              label: const UiText('Edit details'),
                            ),
                          ],
                        ),
                      },
                    ),
                  ),
                  if (draft.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Text(
                        context.tr(draft.error!),
                        key: const ValueKey('wizard-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  if (draft.busy && draft.uploadTotal > 0) ...[
                    LinearProgressIndicator(value: draft.uploadFraction),
                    const SizedBox(height: 8),
                    Text(
                      context.tr(
                        'Uploading photo {done}/{total}',
                        values: {
                          'done': draft.uploadCompleted,
                          'total': draft.uploadTotal,
                        },
                      ),
                      key: const ValueKey('upload-progress'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                  ],
                  FilledButton(
                    key: const ValueKey('wizard-next'),
                    onPressed: draft.busy
                        ? null
                        : () async {
                            FocusScope.of(context).unfocus();
                            if (draft.step < 4) {
                              vm.next();
                            } else {
                              final published = await vm.publish();
                              if (!context.mounted || !published) return;
                              context.go('/my-ads');
                              feedback(context, 'Your listing is now active.');
                            }
                          },
                    child: draft.busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : UiText(
                            draft.step == 4 ? 'Publish listing' : 'Continue',
                          ),
                  ),
                  const SizedBox(height: 14),
                  UiText(
                    live
                        ? 'Private uploads · listing becomes public after validation'
                        : 'Local preview · no payment or backend submission',
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
