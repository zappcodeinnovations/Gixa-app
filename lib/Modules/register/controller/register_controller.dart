import 'package:Gixa/Modules/Auth/controllers/otp_controller.dart';
import 'package:Gixa/Modules/Profile/controllers/profile_controller.dart';
import 'package:Gixa/Modules/rank_predication/model/neet_rank_model.dart';
import 'package:Gixa/Modules/register/model/register_request.dart';
import 'package:Gixa/common/widgets/app_snackbar.dart';
import 'package:Gixa/commonmodels/category_model.dart';
import 'package:Gixa/commonmodels/course_model.dart';
import 'package:Gixa/commonmodels/horizontal_categories_model.dart';
import 'package:Gixa/commonmodels/specialty_model.dart';
import 'package:Gixa/commonmodels/state_model.dart';
import 'package:Gixa/network/app_exception.dart';
import 'package:Gixa/routes/app_routes.dart';
import 'package:Gixa/routes/app_start_controller.dart';
import 'package:Gixa/naivgation/controller/nav_bar_controller.dart';
import 'package:Gixa/services/rank_predict_services.dart';
import 'package:Gixa/services/register_master_api.dart';
import 'package:Gixa/services/register_services.dart';
import 'package:Gixa/services/token_services.dart';
import 'package:Gixa/Modules/register/view/registration_success_dialog.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

enum CourseLevel { ug, pg }

enum CourseType { clinical, nonClinical, paraClinical }

class RegisterController extends GetxController {
  final isLoading = false.obs;
  final RegisterApiService _service = RegisterApiService();

  final isMasterLoading = false.obs;
  final isStateOptionsLoading = false.obs;
  final RegisterMasterApi _masterApi = RegisterMasterApi();

  final states = <StateModel>[].obs;
  final genders = <String>['Male', 'Female', 'Other'].obs;
  final courseLevels = <String>['UG', 'PG'].obs;
  final categories = <CategoryModel>[].obs;
  final masterCategories = <CategoryModel>[].obs;
  final stateCategoryMap = <String, List<String>>{}.obs;

  /// HORIZONTAL RESERVATIONS
  final allStateReservations = <HorizontalReservationModel>[].obs;
  final horizontalReservations = <HorizontalReservationModel>[].obs;

  final selectedHorizontalCategories = <String, bool>{}.obs;

  final stateHorizontalCategoryMap =
      <String, List<HorizontalReservationModel>>{}.obs;

  final neetScoreCtrl = TextEditingController();
  final airRankCtrl = TextEditingController();
  final isPredictingRank = false.obs;
  int _rankRequestId = 0;
  int _airPredictionRevision = 0;
  final isAirPredictionActive = false.obs;
  final showAirPredictionNotice = false.obs;
  bool _isApplyingPredictedAir = false;

  final ugCourses = <String, List<CourseModel>>{}.obs;
  final pgCourses = <String, List<CourseModel>>{}.obs;
  final ugCourseList = <CourseModel>[].obs;
  final statewiseUgCoursesById = <int, List<CourseModel>>{}.obs;
  final statewiseUgCoursesByName = <String, List<CourseModel>>{}.obs;
  final pgCourseList = <CourseModel>[].obs; // NEW
  final statewisePgCourses = <String, List<CourseModel>>{}.obs; // NEW
  final availableCourses = <CourseModel>[].obs;

  final selectedState = Rx<StateModel?>(null);
  final selectedCategory = Rx<CategoryModel?>(null);
  final selectedGender = RxnString();
  final selectedCourseLevel = Rx<CourseLevel?>(null);
  final selectedCourseType = Rx<CourseType?>(null);
  
  final selectedCourseName = RxnString();
  final selectedCourseCategory = RxnString();
  final selectedCourse = Rx<CourseModel?>(null);
  final selectedSpecialty = Rx<SpecialtyModel?>(null);


  @override
  void onInit() {
    super.onInit();
    airRankCtrl.addListener(_handleAirRankChanged);
    loadMasters();
  }

  @override
  void onClose() {
    airRankCtrl.removeListener(_handleAirRankChanged);
    neetScoreCtrl.dispose();
    airRankCtrl.dispose();
    super.onClose();
  }

  void _handleAirRankChanged() {
    if (_isApplyingPredictedAir) {
      return;
    }

    _airPredictionRevision++;

    if (isAirPredictionActive.value || showAirPredictionNotice.value) {
      _clearAirPredictionState();
    }
  }

  void _clearAirPredictionState() {
    isAirPredictionActive.value = false;
    showAirPredictionNotice.value = false;
  }

  Future<void> _predictRankForScore(int score) async {
    final requestId = ++_rankRequestId;
    final revisionAtRequestStart = _airPredictionRevision;
    isPredictingRank.value = true;

    try {
      final response = await NeetRankService.getRank(score);
      final model = NeetRankResponse.fromJson(response);

      if (requestId != _rankRequestId) return;
      if (revisionAtRequestStart != _airPredictionRevision) return;
      if (neetScoreCtrl.text.trim() != score.toString()) return;

      final predictedAir = model.data.predictedAir;
      if (predictedAir > 0) {
        _isApplyingPredictedAir = true;
        try {
          airRankCtrl.text = predictedAir.toString();
          isAirPredictionActive.value = true;
          showAirPredictionNotice.value = true;
        } finally {
          _isApplyingPredictedAir = false;
        }
      } else {
        _clearAirPredictionState();
      }
    } catch (_) {
      if (requestId != _rankRequestId) return;
      if (revisionAtRequestStart != _airPredictionRevision) return;
      if (neetScoreCtrl.text.trim() != score.toString()) return;
      _clearAirPredictionState();
    } finally {
      if (requestId == _rankRequestId) {
        isPredictingRank.value = false;
      }
    }
  }

  Future<void> predictRank() async {
    final rawScore = neetScoreCtrl.text.trim();

    if (rawScore.isEmpty) {
      AppSnackbar.show(
        "Validation",
        "Please enter your NEET score",
        snackPosition: SnackPosition.TOP,
      );
      return;
    }

    final score = int.tryParse(rawScore);

    if (score == null || score < 0 || score > 720) {
      AppSnackbar.show(
        "Validation",
        "Enter valid NEET score (0-720)",
        snackPosition: SnackPosition.TOP,
      );
      return;
    }

    await _predictRankForScore(score);
  }

  static const Set<String> _excludedRegistrationStates = {'mcc', 'aaccc'};

  static List<StateModel> filterRegistrationStates(List<StateModel> rawStates) {
    return rawStates
        .where(
          (s) => !_excludedRegistrationStates.contains(
            s.name.trim().toLowerCase(),
          ),
        )
        .toList();
  }

  Future<void> loadMasters() async {
    try {
      isMasterLoading.value = true;

      final data = await _masterApi.fetchRegisterOptions();

      final rawStates = List<StateModel>.from(data['states'] ?? []);
      states.assignAll(filterRegistrationStates(rawStates));

      final loadedGenders = List<String>.from(data['genders'] ?? []);
      if (loadedGenders.isNotEmpty) {
        genders.assignAll(loadedGenders);
      }

      final loadedLevels = List<String>.from(data['course_levels'] ?? []);
      if (loadedLevels.isNotEmpty) {
        courseLevels.assignAll(loadedLevels);
      }
    } catch (e) {
      print('❌ Register options load error: $e');
      AppSnackbar.show(
        'Error',
        e is AppException ? e.message : 'Failed to load dropdown data',
      );
    } finally {
      isMasterLoading.value = false;
    }
  }

  static bool isFemaleGender(String? gender) {
    final normalized = (gender ?? '').trim().toLowerCase();
    return normalized == 'female' || normalized == 'f';
  }

  void onGenderSelected(String? gender) {
    selectedGender.value = gender;
    applyGenderFilterToReservations();
  }

  void applyGenderFilterToReservations() {
    final femaleSelected = isFemaleGender(selectedGender.value);
    final visible = allStateReservations.where((item) {
      final requiredGender = item.gender?.trim();
      if (requiredGender == null || requiredGender.isEmpty) {
        return true;
      }
      if (requiredGender.toLowerCase() == 'female' ||
          requiredGender.toLowerCase() == 'f') {
        return femaleSelected;
      }
      return requiredGender.toLowerCase() ==
          (selectedGender.value ?? '').trim().toLowerCase();
    }).toList();

    horizontalReservations.assignAll(visible);

    final visibleCodes = visible.map((e) => e.reservationCode).toSet();
    selectedHorizontalCategories.removeWhere(
      (code, _) => !visibleCodes.contains(code),
    );
  }

  Future<void> updateCategoriesByState(StateModel state) async {
    selectedState.value = state;
    selectedCategory.value = null;
    categories.clear();
    allStateReservations.clear();
    horizontalReservations.clear();
    selectedHorizontalCategories.clear();
    ugCourseList.clear();
    pgCourseList.clear();
    availableCourses.clear();
    selectedCourseName.value = null;
    selectedCourseCategory.value = null;
    selectedCourse.value = null;
    selectedSpecialty.value = null;

    try {
      isStateOptionsLoading.value = true;
      final data = await _masterApi.fetchRegisterStateOptions(state.id);

      if (selectedState.value?.id != state.id) return;

      final loadedCategories = List<CategoryModel>.from(
        data['categories'] ?? [],
      );
      categories.assignAll(loadedCategories);

      final loadedReservations = List<HorizontalReservationModel>.from(
        data['reservations'] ?? [],
      );
      allStateReservations.assignAll(loadedReservations);
      applyGenderFilterToReservations();

      ugCourseList.assignAll(List<CourseModel>.from(data['courses_ug'] ?? []));
      pgCourseList.assignAll(List<CourseModel>.from(data['courses_pg'] ?? []));
      _refreshAvailableCourses();
    } catch (e) {
      if (selectedState.value?.id != state.id) return;
      AppSnackbar.show(
        'Error',
        e is AppException ? e.message : 'Please select a valid state.',
        snackPosition: SnackPosition.TOP,
      );
    } finally {
      if (selectedState.value?.id == state.id) {
        isStateOptionsLoading.value = false;
      }
    }
  }

  List<String> get selectedHorizontalReservationCodes {
    return selectedHorizontalCategories.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();
  }

  String? get formattedReservationsForRequest {
    final codes = selectedHorizontalReservationCodes;
    if (codes.isEmpty) return null;
    return codes.join(',');
  }

  void toggleHorizontalCategory(String code, bool value) {
    final selectedCount = selectedHorizontalCategories.values
        .where((e) => e == true)
        .length;

    /// LIMIT = 2
    if (value &&
        selectedHorizontalCategories[code] != true &&
        selectedCount >= 2) {
      AppSnackbar.show(
        "Selection Limit Reached",
        "You can select up to two applicable reservation categories only.",
        snackPosition: SnackPosition.TOP,
      );

      return;
    }

    selectedHorizontalCategories[code] = value;
  }

  bool get isHorizontalReservationValid {
    return selectedHorizontalReservationCodes.length <= 2;
  }

  List<CourseModel> get _ugCoursesForSelection {
    if (ugCourseList.isNotEmpty) {
      return ugCourseList;
    }

    final merged = <CourseModel>[];
    final seenIds = <int>{};

    for (final bucket in ugCourses.values) {
      for (final course in bucket) {
        if (seenIds.add(course.id)) {
          merged.add(course);
        }
      }
    }

    return merged;
  }

  List<CourseModel> get coursesByType {
    final key = switch (selectedCourseType.value) {
      CourseType.clinical => 'clinical',
      CourseType.nonClinical => 'non_clinical',
      CourseType.paraClinical => 'para_clinical',
      _ => null,
    };

    if (key == null) return [];
    return _currentLevelCourses[key] ?? [];
  }

  Map<String, List<CourseModel>> get _currentLevelCourses {
    // PG uses flat list now, so this is only left here in case it's needed elsewhere.
    return {};
  }

  void onCourseLevelSelected(CourseLevel level) {
    if (selectedCourseLevel.value == level) return;

    selectedCourseLevel.value = level;
    selectedCourseType.value = null;
    selectedCourseName.value = null;
    selectedCourseCategory.value = null;
    selectedCourse.value = null;
    selectedSpecialty.value = null;
    _refreshAvailableCourses();
  }

  void onCourseTypeSelected(CourseType type) {
    if (selectedCourseType.value == type) return;

    selectedCourseType.value = type;
    selectedCourse.value = null;
    selectedSpecialty.value = null;
    _refreshAvailableCourses();
  }

  void onCourseSelected(CourseModel course) {
    selectedCourse.value = course;
    selectedSpecialty.value = null;
  }

  List<String> get uniqueCourseNames {
    return availableCourses.map((c) => c.name).toSet().toList();
  }

  List<String> get availableCourseCategories {
    if (selectedCourseName.value == null) return [];
    return availableCourses
        .where((c) => c.name == selectedCourseName.value)
        .map((c) => c.category ?? '')
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();
  }

  void onCourseNameSelected(String name) {
    selectedCourseName.value = name;
    selectedCourseCategory.value = null;
    selectedCourse.value = null;
    selectedSpecialty.value = null;
    
    final matchingCourses = availableCourses.where((c) => c.name == name).toList();
    if (selectedCourseLevel.value == CourseLevel.ug || matchingCourses.length == 1) {
      if (matchingCourses.isNotEmpty) {
        onCourseSelected(matchingCourses.first);
      }
    }
  }

  void onCourseCategorySelected(String category) {
    selectedCourseCategory.value = category;
    selectedSpecialty.value = null;
    
    try {
      final match = availableCourses.firstWhere(
        (c) => c.name == selectedCourseName.value && c.category == category,
      );
      onCourseSelected(match);
    } catch (_) {
      selectedCourse.value = null;
    }
  }

  void _refreshAvailableCourses() {
    if (selectedCourseLevel.value == CourseLevel.ug) {
      final state = selectedState.value;
      if (state != null) {
        final byId = statewiseUgCoursesById[state.id];
        if (byId != null) {
          availableCourses.assignAll(byId);
          return;
        }
        final byName = statewiseUgCoursesByName[state.name.trim().toLowerCase()];
        if (byName != null) {
          availableCourses.assignAll(byName);
          return;
        }
      }
      availableCourses.assignAll(_ugCoursesForSelection);
      return;
    }

    if (selectedCourseLevel.value == CourseLevel.pg) {
      if (selectedState.value != null && statewisePgCourses.containsKey(selectedState.value!.name)) {
        availableCourses.assignAll(statewisePgCourses[selectedState.value!.name]!);
      } else {
        availableCourses.assignAll(pgCourseList); // NEW: Use flat list
      }
      return;
    }

    availableCourses.clear();
  }

  bool get shouldShowSpecialty =>
      selectedCourseLevel.value == CourseLevel.pg &&
      (selectedCourse.value?.specialties.isNotEmpty ?? false);

  bool get shouldShowCourseType =>
      false; // NEW: Course Type not needed for PG anymore

  bool get isDropdownValid =>
      selectedState.value != null &&
      selectedCategory.value != null &&
      selectedCourseLevel.value != null &&
      (!shouldShowCourseType || selectedCourseType.value != null) &&
      selectedCourse.value != null &&
      (!shouldShowSpecialty || selectedSpecialty.value != null);

  String _normalizeCategoryName(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  Future<void> register(RegisterStudentRequest request) async {
    if (isLoading.value) return;

    try {
      isLoading.value = true;

      final data = await _service.registerStudent(request);

      await TokenService.saveTokens(
        accessToken: data.accessToken,
        refreshToken: data.refreshToken,
      );

      final appStart = Get.find<AppStartController>();
      await appStart.registrationCompleted();

      final navController = Get.isRegistered<MainNavController>()
          ? Get.find<MainNavController>()
          : Get.put(MainNavController(), permanent: true);
      navController.requestSubscriptionPopup();

      if (Get.isRegistered<OtpController>()) {
        Get.find<OtpController>().isLoggedIn.value = true;
      }

      Get.dialog(
        RegistrationSuccessDialog(
          firstName: request.firstName,
          airRank: request.allIndiaRank,
          onContinue: () {
            if (Get.isDialogOpen ?? false) {
              Get.back();
            }
            Get.offAllNamed(AppRoutes.mainNav);
            Future.microtask(() async {
              try {
                final profileController = Get.find<ProfileController>();
                await profileController.fetchProfile();
              } catch (_) {}
            });
          },
        ),
        barrierDismissible: false,
      );
    } catch (e) {
      if (e is AppException) {
        AppSnackbar.show('Failed', e.message);
      } else {
        AppSnackbar.show('Error', e.toString());
      }
    } finally {
      isLoading.value = false;
    }
  }
}
