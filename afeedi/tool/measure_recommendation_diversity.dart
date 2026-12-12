import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:afeedi/models/recommendation.dart';
import 'package:afeedi/services/personalized_recommendation_service.dart';
import 'package:flutter_test/flutter_test.dart';

double _adjacentSameCategoryRate(List<Recommendation> items) {
  if (items.length < 2) return 0.0;
  var same = 0;
  for (var i = 0; i < items.length - 1; i++) {
    if (items[i].category == items[i + 1].category) same++;
  }
  return same / (items.length - 1);
}

int _maxConsecutiveStreak(List<Recommendation> items) {
  if (items.isEmpty) return 0;
  var best = 1;
  var cur = 1;
  for (var i = 1; i < items.length; i++) {
    if (items[i].category == items[i - 1].category) {
      cur++;
      if (cur > best) best = cur;
    } else {
      cur = 1;
    }
  }
  return best;
}

double _meanTopKRelevance(List<Recommendation> items, int k) {
  final take = math.min(k, items.length);
  if (take == 0) return 0.0;
  var total = 0.0;
  for (var i = 0; i < take; i++) {
    total += items[i].relevanceScore;
  }
  return total / take;
}

void main() {
  test('measure applyDiversityToRecommendations across 1000 seeded feeds', () {
    final svc = PersonalizedRecommendationService.instance;
    const categories = ['video', 'article', 'podcast'];
    const platforms = ['YouTube', 'Netflix', 'Medium', 'Spotify'];
    const trials = 1000;
    const feedSize = 12;

    var baseAdjSum = 0.0;
    var divAdjSum = 0.0;
    var baseStreakSum = 0;
    var divStreakSum = 0;
    var baseTop3Sum = 0.0;
    var divTop3Sum = 0.0;

    final sw = Stopwatch()..start();
    for (var t = 0; t < trials; t++) {
      svc.setRandom(math.Random(1000 + t));
      final feed = List<Recommendation>.generate(feedSize, (i) {
        return Recommendation(
          id: 'item_${t}_$i',
          title: 'Item $i',
          description: 'Sample item $i',
          imageUrl: 'https://example.com/$i.png',
          platform: platforms[(t + i) % platforms.length],
          category: categories[i % categories.length],
          durationSeconds: 300,
          relevanceScore: double.parse((0.98 - i * 0.05).toStringAsFixed(4)),
          recommendationReason: 'Interest match',
          createdAt: DateTime(2026, 12, 12),
        );
      });

      final output = svc.applyDiversityToRecommendations(feed, diversityFactor: 0.7);
      baseAdjSum += _adjacentSameCategoryRate(feed);
      divAdjSum += _adjacentSameCategoryRate(output);
      baseStreakSum += _maxConsecutiveStreak(feed);
      divStreakSum += _maxConsecutiveStreak(output);
      baseTop3Sum += _meanTopKRelevance(feed, 3);
      divTop3Sum += _meanTopKRelevance(output, 3);
    }
    sw.stop();

    final report = <String, dynamic>{
      'benchmark': 'applyDiversityToRecommendations',
      'algorithm_version': PersonalizedRecommendationService.algorithmVersion,
      'trials': trials,
      'feed_size': feedSize,
      'categories': categories,
      'elapsed_ms': sw.elapsedMilliseconds,
      'baseline_round_robin_feed': {
        'mean_adjacent_same_category_rate': double.parse((baseAdjSum / trials).toStringAsFixed(4)),
        'mean_max_consecutive_streak': double.parse((baseStreakSum / trials).toStringAsFixed(4)),
        'mean_top3_relevance_score': double.parse((baseTop3Sum / trials).toStringAsFixed(4)),
      },
      'apply_diversity_output': {
        'mean_adjacent_same_category_rate': double.parse((divAdjSum / trials).toStringAsFixed(4)),
        'mean_max_consecutive_streak': double.parse((divStreakSum / trials).toStringAsFixed(4)),
        'mean_top3_relevance_score': double.parse((divTop3Sum / trials).toStringAsFixed(4)),
      },
    };

    final outFile = File('../results/recommendation_diversity_benchmark.json');
    outFile.parent.createSync(recursive: true);
    outFile.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(report)}\n');
    expect(outputFileExists(outFile), isTrue);
  });
}

bool outputFileExists(File f) => f.existsSync() && f.lengthSync() > 0;
