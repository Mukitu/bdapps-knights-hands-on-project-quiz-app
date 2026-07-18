import 'package:flutter/material.dart';

import '../models/quiz_category.dart';
import 'quiz_category_widget.dart';

class CategoryTypeWidget extends StatelessWidget {
  const CategoryTypeWidget({super.key, required this.categories});

  final List<QuizCategory> categories;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      itemCount: categories.length,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
      itemBuilder: (context, index) {
        return QuizCategoryWidget(category: categories[index]);
      },
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        childAspectRatio: 0.95,
      ),
    );
  }
}
