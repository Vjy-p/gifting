import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../controllers/catalogue_controller.dart';

class WebFilterWidget extends StatelessWidget {
  const WebFilterWidget({
    super.key,
    required this.controller,
    this.scrollController,
  });

  final CatalogueController controller;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => SingleChildScrollView(
        controller: scrollController,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Filters',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                TextButton(
                  onPressed: controller.clearFilters,
                  child: const Text('Clear all'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _sectionTitle('Category'),
            ...controller.categories.map(
              (category) => RadioGroup(
                groupValue: controller.selectedCategory.value,
                onChanged: (value) {
                  if (value != null) {
                    controller.selectCategory(value);
                  }
                },
                child: RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(category),
                  value: category,
                ),
              ),
            ),
            const Divider(height: 30),
            _sectionTitle('Occasions'),
            ...controller.occasionsList.map(
              (occasion) => CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(occasion),
                value: controller.selectedOccasions.contains(occasion),
                onChanged: (value) {
                  controller.toggleOccasion(occasion);
                },
              ),
            ),
            const Divider(height: 30),
            _sectionTitle('Price range'),
            ...List.generate(
              controller.budgetOptions.length,
              (index) => RadioGroup(
                groupValue: controller.selectedBudgetIndex.value,
                onChanged: (value) {
                  if (value != null) {
                    controller.selectBudget(value);
                  }
                },
                child: RadioListTile<int>(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(controller.budgetOptions[index]),
                  value: index,
                ),
              ),
            ),
            const Divider(height: 30),
            _sectionTitle('Customisation'),
            ...controller.customisationOptions.map(
              (customisation) => CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(customisation),
                value: controller.selectedCustomisations.contains(
                  customisation,
                ),
                onChanged: (value) {
                  controller.toggleCustomisation(customisation);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    );
  }
}
