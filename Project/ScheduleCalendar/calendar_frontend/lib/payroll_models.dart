class PayrollJob {
  final int id;
  final String title;
  final String place;
  final String salaryType;
  final double salaryAmount;
  final String transportType;
  final double transportAmount;

  const PayrollJob({
    required this.id,
    required this.title,
    required this.place,
    required this.salaryType,
    required this.salaryAmount,
    this.transportType = 'NONE',
    this.transportAmount = 0,
  });

  factory PayrollJob.fromJson(Map<String, dynamic> json) => PayrollJob(
    id: (json['id'] as num).toInt(),
    title: json['title']?.toString() ?? '',
    place: json['place']?.toString() ?? '',
    salaryType: json['salaryType']?.toString() ?? 'HOURLY',
    salaryAmount: (json['salaryAmount'] as num?)?.toDouble() ?? 0,
    transportType: json['transportType']?.toString() ?? 'NONE',
    transportAmount: (json['transportAmount'] as num?)?.toDouble() ?? 0,
  );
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
