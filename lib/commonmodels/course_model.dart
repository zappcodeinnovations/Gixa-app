import 'specialty_model.dart';

class CourseModel {
  final int id;
  final String name;
  final String? category;
  final List<SpecialtyModel> specialties;

  CourseModel({
    required this.id,
    required this.name,
    this.category,
    required this.specialties,
  });

  factory CourseModel.fromJson(Map<String, dynamic> json) {
    return CourseModel(
      id: json['id'] ?? 0,
      name: (json['course_name'] ?? json['name'] ?? '').toString().trim(),
      category: json['category']?.toString(),
      specialties: (json['specialties'] as List<dynamic>? ?? [])
          .map((e) => SpecialtyModel.fromJson(e))
          .toList(),
    );
  }
}
