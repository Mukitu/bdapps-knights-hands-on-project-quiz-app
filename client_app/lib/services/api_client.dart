import 'package:dio/dio.dart';

import '../models/question.dart';
import '../utils/logger.dart';

class ApiClient {
  static const String _baseUrl = 'https://opentdb.com/api.php';
  late Dio _dio;

  ApiClient({Dio? dio}) {
    _dio =
        dio ??
        Dio(
          BaseOptions(
            baseUrl: _baseUrl,
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
          ),
        );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          AppLogger.debug('Requesting: ${options.method} ${options.uri}');
          return handler.next(options);
        },
        onResponse: (response, handler) {
          AppLogger.debug('Response: ${response.statusCode} ${response.data}');
          return handler.next(response);
        },
        onError: (DioException e, handler) {
          AppLogger.error('ApiClient HTTP error: ${e.message}');
          return handler.next(e);
        },
      ),
    );
  }

  Future<List<Question>> fetchQuestions({
    int amount = 10,
    String difficulty = 'medium',
    int? category,
  }) async {
    final query = <String, dynamic>{
      'amount': amount,
      'difficulty': difficulty,
      'category': ?category,
    };
    final response = await _dio.get('', queryParameters: query);

    if (response.statusCode == 200) {
      final data = response.data;
      final List<Question> questions = (data['results'] as List)
          .map((json) => Question.fromJson(json))
          .toList();
      AppLogger.debug('Fetched ${questions.length} questions from API');
      return questions;
    } else {
      throw Exception('Failed to fetch questions (${response.statusCode})');
    }
  }
}
