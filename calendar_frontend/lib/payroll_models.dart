import 'dart:async';
import 'package:http/http.dart' as http;

class PayrollJob {
  final int id;
  final String title;
  final String place;
  final String salaryType;
  final double salaryAmount;
  final String transportType;
  final double transportAmount;
  final double? taxRatePercent;

  const PayrollJob({
    required this.id,
    required this.title,
    required this.place,
    required this.salaryType,
    required this.salaryAmount,
    this.transportType = 'NONE',
    this.transportAmount = 0,
    this.taxRatePercent = 0,
  });

  factory PayrollJob.fromJson(Map<String, dynamic> json) => PayrollJob(
    id: (json['id'] as num).toInt(),
    title: json['title']?.toString() ?? '',
    place: json['place']?.toString() ?? '',
    salaryType: json['salaryType']?.toString() ?? 'HOURLY',
    salaryAmount: (json['salaryAmount'] as num?)?.toDouble() ?? 0,
    transportType: json['transportType']?.toString() ?? 'NONE',
    transportAmount: (json['transportAmount'] as num?)?.toDouble() ?? 0,
    taxRatePercent: (json['taxRatePercent'] as num?)?.toDouble(),
  );
}

Future<http.Response> getPayrollResourceWithRetry(
  Uri uri, {
  required Map<String, String> headers,
}) async {
  const retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];
  Object? lastError;

  for (var attempt = 0; attempt <= retryDelays.length; attempt++) {
    try {
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 15));
      final shouldRetry =
          response.statusCode == 408 ||
          response.statusCode == 425 ||
          response.statusCode == 429 ||
          response.statusCode >= 500;
      if (!shouldRetry || attempt == retryDelays.length) return response;
      lastError = Exception('HTTP ${response.statusCode}: ${response.body}');
    } on Exception catch (error) {
      if (attempt == retryDelays.length) {
        throw Exception(
          'Request failed after ${retryDelays.length + 1} attempts: $error',
        );
      }
      lastError = error;
    }
    await Future<void>.delayed(retryDelays[attempt]);
  }

  throw Exception('Request failed after retries: $lastError');
}

class PayrollBonus {
  final int id;
  final int? jobId;
  final String title;
  final double amount;
  final DateTime bonusDate;
  final String memo;

  const PayrollBonus({
    required this.id,
    required this.jobId,
    required this.title,
    required this.amount,
    required this.bonusDate,
    required this.memo,
  });

  factory PayrollBonus.fromJson(Map<String, dynamic> json) => PayrollBonus(
    id: (json['id'] as num).toInt(),
    jobId: (json['jobId'] as num?)?.toInt(),
    title: json['title']?.toString() ?? '',
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    bonusDate: DateTime.parse(json['bonusDate'].toString()),
    memo: json['memo']?.toString() ?? '',
  );
}
