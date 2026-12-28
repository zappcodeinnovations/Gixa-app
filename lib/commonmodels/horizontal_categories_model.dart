class HorizontalReservationModel {
  final String reservationName;
  final String reservationCode;
  final String? question;
  final String? description;
  final String? gender;

  HorizontalReservationModel({
    required this.reservationName,
    required this.reservationCode,
    this.question,
    this.description,
    this.gender,
  });

  factory HorizontalReservationModel.fromJson(
    Map<String, dynamic> json,
  ) {
    return HorizontalReservationModel(
      reservationName:
          (json['reservation_name'] ?? json['question'] ?? '').toString(),
      reservationCode:
          (json['reservation_code'] ?? json['code'] ?? '').toString(),
      question: json['question']?.toString(),
      description: json['description']?.toString(),
      gender: json['gender']?.toString(),
    );
  }
}