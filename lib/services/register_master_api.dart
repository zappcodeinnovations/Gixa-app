import 'package:Gixa/commonmodels/category_model.dart';
import 'package:Gixa/commonmodels/course_model.dart';
import 'package:Gixa/commonmodels/horizontal_categories_model.dart';
import 'package:Gixa/commonmodels/quata_model.dart';
import 'package:Gixa/commonmodels/round_model.dart';
import 'package:Gixa/commonmodels/specialty_model.dart';
import 'package:Gixa/commonmodels/state_model.dart';
import 'package:Gixa/network/api_client.dart';
import 'package:Gixa/network/api_endpoints.dart';
import 'package:Gixa/network/app_exception.dart';

class RegisterMasterApi {
  /// 🔹 INITIAL SIGNUP OPTIONS: GET /api/student/register/options/
  Future<Map<String, dynamic>> fetchRegisterOptions({
    bool showGlobalNetworkError = true,
  }) async {
    final response = await ApiClient.get(
      ApiEndpoints.registerOptions,
      showGlobalNetworkError: showGlobalNetworkError,
    );

    if (response['status'] == false) {
      throw AppException(
        message: (response['message'] ?? 'Failed to load registration options')
            .toString(),
      );
    }

    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : Map<String, dynamic>.from(
            (response['data'] as Map?) ?? <String, dynamic>{},
          );

    final states = (data['states'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => StateModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final genders = (data['genders'] as List<dynamic>? ?? [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final courseLevels = (data['course_levels'] as List<dynamic>? ?? [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();

    return {
      'states': states,
      'genders': genders,
      'course_levels': courseLevels,
    };
  }

  /// 🔹 STATE-SCOPED SIGNUP OPTIONS: GET /api/student/register/options/?state_id=<id>
  Future<Map<String, dynamic>> fetchRegisterStateOptions(
    int stateId, {
    bool showGlobalNetworkError = true,
  }) async {
    final response = await ApiClient.get(
      ApiEndpoints.registerOptions,
      queryParameters: {'state_id': stateId},
      showGlobalNetworkError: showGlobalNetworkError,
    );

    if (response['status'] == false) {
      throw AppException(
        message:
            (response['message'] ?? 'Please select a valid state.').toString(),
      );
    }

    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : Map<String, dynamic>.from(
            (response['data'] as Map?) ?? <String, dynamic>{},
          );

    final stateJson = data['state'];
    final StateModel? state = stateJson is Map
        ? StateModel.fromJson(Map<String, dynamic>.from(stateJson))
        : null;

    final categories = (data['categories'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => CategoryModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final reservations = (data['reservations'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map(
          (e) => HorizontalReservationModel.fromJson(
            Map<String, dynamic>.from(e),
          ),
        )
        .toList();

    final coursesMap = data['courses'] is Map
        ? Map<String, dynamic>.from(data['courses'] as Map)
        : <String, dynamic>{};

    final coursesUg = (coursesMap['UG'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => CourseModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final coursesPg = (coursesMap['PG'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => CourseModel.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return {
      'state': state,
      'categories': categories,
      'reservations': reservations,
      'courses_ug': coursesUg,
      'courses_pg': coursesPg,
    };
  }

  Future<Map<String, dynamic>> fetchMasters({
    bool showGlobalNetworkError = true,
    bool forceRefresh = false,
  }) async {
    final response = await ApiClient.get(
      ApiEndpoints.masters,
      showGlobalNetworkError: showGlobalNetworkError,
      requestPolicy: RequestPolicy(
        ttl: Duration(minutes: 5),
        forceRefresh: forceRefresh,
      ),
    );

    /// 🔹 STATES
    final List<StateModel> states = (response['states'] as List<dynamic>? ?? [])
        .map((e) => StateModel.fromJson(e))
        .toList();

    /// 🔹 CATEGORIES
    final List<CategoryModel> categories =
        (response['categories'] as List<dynamic>? ?? [])
            .map((e) => CategoryModel.fromJson(e))
            .toList();

    /// 🔹 QUOTAS
    final List<QuotaModel> quotas = (response['quotas'] as List<dynamic>? ?? [])
        .map((e) => QuotaModel.fromJson(e))
        .toList();

    /// 🔹 ✅ ROUNDS (NEW)
    final List<RoundModel> rounds =
        (response['rounds'] as List<dynamic>? ?? [])
            .map((e) => RoundModel.fromJson(e))
            .where((e) => e.isActive) // optional but recommended
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order)); // sort by order

    /// 🔹 COURSES
    final Map<String, dynamic> coursesResponse =
        response['courses'] as Map<String, dynamic>? ?? {};

    final Map<String, Map<String, List<CourseModel>>> courses = {
      'UG': _parseCourseLevel(coursesResponse['UG']),
      'PG': _parseCourseLevel(coursesResponse['PG']),
    };
    final List<CourseModel> coursesForUg =
        (response['courses_for_ug'] as List<dynamic>? ?? [])
            .map((e) => CourseModel.fromJson(e))
            .toList();

    /// 🔹 STATEWISE COURSES FOR UG
    final Map<int, List<CourseModel>> statewiseUgCoursesById = {};
    final Map<String, List<CourseModel>> statewiseUgCoursesByName = {};
    final List<dynamic> rawStatewiseUgCourses =
        response['statewise_courses_for_ug'] as List<dynamic>? ?? [];
    for (var stateItem in rawStatewiseUgCourses) {
      if (stateItem is! Map<String, dynamic>) continue;
      final dynamic rawStateId = stateItem['state_id'];
      final int? stateId = rawStateId is int
          ? rawStateId
          : int.tryParse(rawStateId?.toString() ?? '');
      final String stateName = (stateItem['state'] ?? '').toString().trim();

      final List<CourseModel> parsedCourses =
          (stateItem['courses'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>()
              .map((c) => CourseModel.fromJson(c))
              .toList();

      if (stateId != null) {
        statewiseUgCoursesById[stateId] = parsedCourses;
      }
      if (stateName.isNotEmpty) {
        statewiseUgCoursesByName[stateName.toLowerCase()] = parsedCourses;
      }
    }

    /// 🔹 COURSES FOR PG (NEW)
    final List<CourseModel> coursesForPg = [];
    final List<dynamic> rawPgCourses =
        response['courses_for_pg'] as List<dynamic>? ?? [];
    for (var degreeItem in rawPgCourses) {
      if (degreeItem is! Map<String, dynamic>) continue;

      final degreeName = degreeItem['degree']?.toString() ?? '';
      final categoryName = degreeItem['category']?.toString() ?? ''; // NEW
      if (degreeName.isEmpty) continue;

      final innerCourses = degreeItem['courses'] as List<dynamic>? ?? [];

      final allSpecialties = <SpecialtyModel>[];
      int courseId = 0;

      for (var c in innerCourses) {
        if (c is! Map<String, dynamic>) continue;
        final cModel = CourseModel.fromJson(c);
        allSpecialties.addAll(cModel.specialties);
        if (courseId == 0) courseId = cModel.id;
      }

      coursesForPg.add(
        CourseModel(
          id: courseId,
          name: degreeName,
          category: categoryName, // NEW
          specialties: allSpecialties,
        ),
      );
    }

    /// 🔹 STATEWISE COURSES FOR PG (NEW)
    final Map<String, List<CourseModel>> statewiseCoursesForPg = {};
    final List<dynamic> rawStatewisePgCourses =
        response['statewise_courses_for_pg'] as List<dynamic>? ?? [];
    for (var stateItem in rawStatewisePgCourses) {
      if (stateItem is! Map<String, dynamic>) continue;
      final stateName = stateItem['state']?.toString() ?? '';
      if (stateName.isEmpty) continue;

      final degreesList = stateItem['degrees'] as List<dynamic>? ?? [];
      final parsedCourses = <CourseModel>[];
      for (var degreeItem in degreesList) {
        if (degreeItem is! Map<String, dynamic>) continue;
        final degreeName = degreeItem['degree']?.toString() ?? '';
        final categoryName = degreeItem['category']?.toString() ?? ''; // NEW
        if (degreeName.isEmpty) continue;
        final innerCourses = degreeItem['courses'] as List<dynamic>? ?? [];
        final allSpecialties = <SpecialtyModel>[];
        int courseId = 0;
        for (var c in innerCourses) {
          if (c is! Map<String, dynamic>) continue;
          final cModel = CourseModel.fromJson(c);
          allSpecialties.addAll(cModel.specialties);
          if (courseId == 0) courseId = cModel.id;
        }
        parsedCourses.add(
          CourseModel(
            id: courseId,
            name: degreeName,
            category: categoryName, // NEW
            specialties: allSpecialties,
          ),
        );
      }
      statewiseCoursesForPg[stateName] = parsedCourses;
    }

    final statewiseCities = _parseStatewiseCities(response['statewise_cities']);

    return {
      'states': states,
      'categories': categories,
      'quotas': quotas,
      'rounds': rounds,
      'courses': courses,
      'courses_for_ug': coursesForUg,
      'statewise_courses_for_ug_by_id': statewiseUgCoursesById,
      'statewise_courses_for_ug': statewiseUgCoursesByName,
      'courses_for_pg': coursesForPg,
      'statewise_courses_for_pg': statewiseCoursesForPg,

      /// STATEWISE CATEGORY
      'statewise_categories': response['statewise_categories'],

      /// HORIZONTAL RESERVATIONS
      'statewise_horizontal_categories':
          response['statewise_horizontal_categories'],

      /// STATEWISE CITIES
      'statewise_cities': statewiseCities,
      'mcc_statewise_city_summary': response['mcc_statewise_city_summary'],
    };
  }

  /// 🔁 Helper to parse UG / PG structure
  Map<String, List<CourseModel>> _parseCourseLevel(dynamic levelData) {
    if (levelData == null || levelData is! Map<String, dynamic>) {
      return {'clinical': [], 'non_clinical': [], 'para_clinical': []};
    }

    return {
      'clinical': (levelData['clinical'] as List<dynamic>? ?? [])
          .map((e) => CourseModel.fromJson(e))
          .toList(),

      'non_clinical': (levelData['non_clinical'] as List<dynamic>? ?? [])
          .map((e) => CourseModel.fromJson(e))
          .toList(),

      'para_clinical': (levelData['para_clinical'] as List<dynamic>? ?? [])
          .map((e) => CourseModel.fromJson(e))
          .toList(),
    };
  }

  Map<String, List<String>> _parseStatewiseCities(dynamic rawData) {
    final items =
        (rawData as Map<String, dynamic>?)?['data'] as List<dynamic>? ??
        const [];
    final statewiseCities = <String, List<String>>{};

    for (final item in items) {
      if (item is! Map<String, dynamic>) continue;

      final stateName = (item['state'] ?? '').toString().trim();
      if (stateName.isEmpty) continue;

      final seen = <String>{};
      final cities = <String>[];

      for (final city in item['cities'] as List<dynamic>? ?? const []) {
        final cleanedCity = _cleanCityName(city, stateName);
        if (cleanedCity == null) continue;

        final normalizedCity = _normalizeLookup(cleanedCity);
        if (seen.add(normalizedCity)) {
          cities.add(cleanedCity);
        }
      }

      cities.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

      if (cities.isNotEmpty) {
        statewiseCities[stateName] = cities;
      }
    }

    return statewiseCities;
  }

  String? _cleanCityName(dynamic rawValue, String stateName) {
    var value = rawValue?.toString().trim() ?? '';
    if (value.isEmpty) return null;

    value = value.replaceFirst(RegExp(r'^[,\s]+'), '').trim();
    if (value.isEmpty || value.contains('@')) return null;

    if (value.contains(',')) {
      value = value.split(',').first.trim();
    }

    value = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (value.isEmpty) return null;

    final normalizedValue = _normalizeLookup(value);
    if (normalizedValue.isEmpty || normalizedValue == 'none') return null;
    if (normalizedValue == _normalizeLookup(stateName)) return null;

    return value;
  }

  String _normalizeLookup(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
