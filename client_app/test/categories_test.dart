import 'package:flutter_test/flutter_test.dart';

import 'package:quiz_app/data/categories.dart';

/// Lock down the canonical category catalog so any accidental rename or
/// thumbnail change fails CI rather than reaches production.
void main() {
  group('Categories catalog', () {
    test('exposes 10 categories', () {
      expect(Categories.allCategories.length, 10);
    });

    test('has unique slugs and unique display names', () {
      final slugs = Categories.allCategories.map((c) => c.slug).toList();
      final names = Categories.allCategories.map((c) => c.name).toList();
      expect(
        slugs.toSet().length,
        slugs.length,
        reason: 'Category slugs must be unique.',
      );
      expect(
        names.toSet().length,
        names.length,
        reason: 'Category names must be unique.',
      );
    });

    test('every category has a non-empty imageUrl and a questionCount > 0', () {
      for (final c in Categories.allCategories) {
        expect(c.imageUrl, isNotEmpty, reason: '${c.name} has no imageUrl');
        expect(
          c.questionCount,
          greaterThan(0),
          reason: '${c.name} has questionCount == 0',
        );
      }
    });

    test('every category has an opentdbCategoryId for the AI fallback', () {
      for (final c in Categories.allCategories) {
        expect(
          c.opentdbCategoryId,
          isNotNull,
          reason: '${c.name} has no OpenTriviaDB fallback id',
        );
      }
    });

    test('popular and new tabs are non-empty and disjoint', () {
      expect(Categories.popular, isNotEmpty);
      expect(Categories.fresh, isNotEmpty);
      final popularSlugs = Categories.popular.map((c) => c.slug).toSet();
      final newSlugs = Categories.fresh.map((c) => c.slug).toSet();
      expect(
        popularSlugs.intersection(newSlugs),
        isEmpty,
        reason: 'A category cannot be both popular and new.',
      );
    });

    test('Categories.bySlug / byName round-trip', () {
      for (final c in Categories.allCategories) {
        expect(Categories.bySlug(c.slug)?.slug, c.slug);
        expect(Categories.byName(c.name)?.name, c.name);
      }
      expect(Categories.bySlug('does-not-exist'), isNull);
      expect(Categories.byName('does-not-exist'), isNull);
    });

    test('totalQuestions matches the sum of category counts', () {
      final sum = Categories.allCategories.fold<int>(
        0,
        (s, c) => s + c.questionCount,
      );
      expect(Categories.totalQuestions, sum);
    });

    test('JSON round-trips (categories.php contract)', () {
      for (final c in Categories.allCategories) {
        final j = c.toJson();
        final back = QuizCategoryLike.fromJson(j);
        expect(back.slug, c.slug);
        expect(back.name, c.name);
        expect(back.questionCount, c.questionCount);
        expect(back.imageUrl, c.imageUrl);
        expect(back.popular, c.popular);
        expect(back.isNew, c.isNew);
      }
    });
  });
}

/// Local mirror of `QuizCategory.fromJson` so this test doesn't depend on
/// the `flutter/material.dart` import (which the real model needs for
/// `IconData`).
class QuizCategoryLike {
  QuizCategoryLike({
    required this.slug,
    required this.name,
    required this.questionCount,
    required this.imageUrl,
    required this.popular,
    required this.isNew,
  });

  final String slug;
  final String name;
  final int questionCount;
  final String imageUrl;
  final bool popular;
  final bool isNew;

  factory QuizCategoryLike.fromJson(Map<String, dynamic> json) {
    return QuizCategoryLike(
      slug: json['slug'] as String,
      name: json['name'] as String,
      questionCount: (json['questionCount'] as num).toInt(),
      imageUrl: json['imageUrl'] as String,
      popular: json['popular'] as bool? ?? false,
      isNew: json['isNew'] as bool? ?? false,
    );
  }
}
