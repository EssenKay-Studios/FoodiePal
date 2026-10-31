import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ui.dart';

const _credits = [
  ('USDA FoodData Central', 'General foods and household portions. Public domain.', [('fdc.nal.usda.gov', 'https://fdc.nal.usda.gov')]),
  (
    'Open Food Facts',
    'Packaged products sold in India. Contains data from Open Food Facts, available under the Open Database License.',
    [('world.openfoodfacts.org', 'https://world.openfoodfacts.org'), ('Open Database License', 'https://opendatacommons.org/licenses/odbl/1-0/')],
  ),
  ('Indian Nutrient Databank', 'Cooked Indian dishes.', [('View on GitHub', 'https://github.com/lindsayjaacks/Indian-Nutrient-Databank-INDB-')]),
  (
    'Indian Food Composition Tables 2017',
    'Indian ingredients, from the National Institute of Nutrition, Hyderabad.',
    [('nin.res.in', 'https://www.nin.res.in')],
  ),
];

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _open(BuildContext context, String url) async {
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!opened && context.mounted) showToast(context, 'Could not open the link');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('About')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        const Center(
          child: CustomPaint(size: Size.square(84), painter: LogoPainter(1)),
        ),
        const SizedBox(height: 12),
        Text('FoodiePal', textAlign: TextAlign.center, style: context.type.headlineSmall),
        const SizedBox(height: 24),
        Text('Food data', style: context.type.titleLarge),
        const SizedBox(height: 4),
        Text('Nutrition values are estimates.', style: context.type.labelMedium),
        const SizedBox(height: 12),
        for (final (name, note, links) in _credits)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: context.type.titleMedium),
                  const SizedBox(height: 4),
                  Text(note, style: context.type.bodyMedium),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 16,
                    children: [
                      for (final (label, url) in links)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 44),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => _open(context, url),
                          child: Text(label, style: const TextStyle(decoration: TextDecoration.underline)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
