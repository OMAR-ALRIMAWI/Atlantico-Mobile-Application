import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets.dart';
import '../auth/auth_view_model.dart';
import 'models.dart';
import 'view_model.dart';
import '../categories/category_catalog.dart';
import '../../core/localization.dart';

class RequestForm extends ConsumerStatefulWidget {
  const RequestForm({super.key});
  @override
  ConsumerState<RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends ConsumerState<RequestForm> {
  final form = GlobalKey<FormState>();
  final description = TextEditingController();
  final area = TextEditingController(text: 'Gombe');
  String subcategoryId = CategoryCatalog.require(
    CategoryCatalog.servicesId,
  ).subcategories.first.id;
  DateTime? date;
  bool photo = false;
  @override
  void dispose() {
    description.dispose();
    area.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const UiText('Request a service')),
    body: Form(
      key: form,
      child: PageBody(
        children: [
          UiText(
            'A great pro starts with\na little detail.',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 24),
          DropdownButtonFormField<String>(
            initialValue: subcategoryId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: context.tr('What do you need?'),
            ),
            items: CategoryCatalog.require(CategoryCatalog.servicesId)
                .subcategories
                .map(
                  (sub) =>
                      DropdownMenuItem(value: sub.id, child: UiText(sub.name)),
                )
                .toList(),
            onChanged: (v) => subcategoryId = v!,
          ),
          const SizedBox(height: 18),
          TextFormField(
            controller: description,
            validator: context.localizedValidator(requiredText),
            maxLines: 5,
            decoration: InputDecoration(
              labelText: context.tr('Describe the job'),
              alignLabelWithHint: true,
              hintText: context.tr(
                'What needs doing? Include any useful details.',
              ),
            ),
          ),
          const SizedBox(height: 18),
          TextFormField(
            controller: area,
            validator: context.localizedValidator(requiredText),
            decoration: InputDecoration(labelText: context.tr('Neighborhood')),
          ),
          const SizedBox(height: 10),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_month_outlined),
            title: Text(
              date == null
                  ? context.tr('Choose a preferred date')
                  : MaterialLocalizations.of(context).formatCompactDate(date!),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                firstDate: now,
                lastDate: now.add(const Duration(days: 180)),
              );
              if (picked != null && mounted) setState(() => date = picked);
            },
          ),
          OutlinedButton.icon(
            onPressed: () => setState(() => photo = !photo),
            icon: Icon(
              photo ? Icons.check : Icons.add_photo_alternate_outlined,
            ),
            label: UiText(photo ? 'Demo photo attached' : 'Attach demo photo'),
          ),
          const SizedBox(height: 18),
          const ListTile(
            leading: Icon(Icons.lock_outline),
            title: UiText('Your address stays private'),
            subtitle: UiText(
              'Only your neighborhood is shown to providers. Agree the exact address after choosing your provider.',
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              ref
                  .read(marketProvider.notifier)
                  .request(
                    ServiceRequest(
                      CategoryCatalog.require(
                        CategoryCatalog.servicesId,
                      ).findSubcategory(subcategoryId)!.name,
                      CategoryCatalog.servicesId,
                      description.text.trim(),
                      area.text.trim(),
                    ),
                  );
              context.go('/requests');
            },
            child: const UiText('Send request'),
          ),
        ],
      ),
    ),
  );
}

class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(marketProvider).requests;
    return Scaffold(
      appBar: AppBar(title: const UiText('My service requests')),
      body: PageBody(
        children: [
          if (requests.isEmpty)
            const EmptyState(
              Icons.assignment_outlined,
              'Help is a request away',
              'Describe your job to connect with a local provider.',
            ),
          ...requests.map(
            (r) => Card(
              child: ListTile(
                leading: const Icon(Icons.assignment_outlined),
                title: Text(r.title),
                subtitle: Text(
                  '${r.description}\n${r.area} · ${context.tr('Waiting for a provider')}',
                ),
                isThreeLine: true,
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => context.push('/request'),
            child: const UiText('New service request'),
          ),
        ],
      ),
    );
  }
}
