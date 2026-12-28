import 'dart:async';
import 'dart:convert';

import 'package:Gixa/Modules/Profile/controllers/profile_controller.dart';
import 'package:Gixa/Modules/predication/model/chat_message_model.dart';
import 'package:Gixa/Modules/predication/model/state_category_model.dart';
import 'package:Gixa/Modules/subscription/features/feature_names.dart';
import 'package:Gixa/commonmodels/category_model.dart';
import 'package:Gixa/commonmodels/course_model.dart';
import 'package:Gixa/commonmodels/round_model.dart';
import 'package:Gixa/commonmodels/specialty_model.dart';
import 'package:Gixa/commonmodels/state_model.dart';
import 'package:Gixa/network/app_exception.dart';
import 'package:Gixa/routes/app_routes.dart';
import 'package:Gixa/services/prediction_services.dart';
import 'package:Gixa/services/register_master_api.dart';
import 'package:Gixa/services/state_category_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:Gixa/Modules/subscription/controller/subscription_controller.dart';
import 'package:Gixa/Modules/predication/model/predication_model.dart';
import '../view/ai_prediction_result_view.dart';
import 'package:Gixa/common/widgets/app_snackbar.dart';

class PredictionController extends GetxController {
  String _lastProfilePrimaryState = '';
  String _lastProfileCourse = '';

  /// Syncs PredictionController fields with ProfileController's latest profile
  void syncWithProfile(dynamic profileController, {bool forceReset = false}) {
    final p = profileController.profile.value;
    if (p == null) return;
    userAir.value = p.allIndiaRank ?? 0;
    userMarks.value = p.neetScore ?? 0;

    final primaryState = p.state?.trim() ?? '';
    final primaryStateChanged =
        primaryState.isNotEmpty &&
        _lastProfilePrimaryState.isNotEmpty &&
        _lastProfilePrimaryState.toLowerCase() != primaryState.toLowerCase();
    if (primaryState.isNotEmpty) {
      _lastProfilePrimaryState = primaryState;
    }

    // Default to primary state if unselected, forced, or profile primary state changed
    if (forceReset ||
        primaryStateChanged ||
        selectedState.value.isEmpty ||
        selectedState.value == "Select State") {
      selectedState.value = primaryState.isNotEmpty ? primaryState : "Select State";
    }

    final profileCourse = p.course?.trim() ?? '';
    final profileCourseChanged =
        profileCourse.isNotEmpty &&
        _lastProfileCourse.isNotEmpty &&
        _lastProfileCourse.toLowerCase() != profileCourse.toLowerCase();
    if (profileCourse.isNotEmpty) {
      _lastProfileCourse = profileCourse;
    }

    // Update course if unselected, forced, or profile course changed in Admin
    if (forceReset ||
        profileCourseChanged ||
        selectedCourse.value.isEmpty ||
        selectedCourse.value == "Select Course") {
      selectedCourse.value = profileCourse.isNotEmpty ? profileCourse : "Select Course";
      if (profileCourseChanged) {
        selectedSpecialty.value = "Select Specialty";
        selectedSpecialtyId.value = null;
        statewiseSelectedCourses.clear();
      }
    }

    if (selectedCategory.value.isEmpty || forceReset) {
      selectedCategory.value = p.category ?? "";
    }
    if (selectedSpecialty.value.isEmpty || forceReset) {
      selectedSpecialty.value = "Select Specialty";
    }
    selectedGender.value = p.gender ?? "M";
    if (selectedQuota.value.isEmpty || forceReset) {
      selectedQuota.value = p.quota ?? "";
    }
    if (selectedInstituteType.value.isEmpty || forceReset) {
      selectedInstituteType.value = p.instituteType ?? "Both";
    }
    _syncInstituteTypeWithState();
    if (p.horizontals != null && p.horizontals!.isNotEmpty) {
      selectedHorizontals.clear();

      lockedHorizontals.clear();
    } else {
      selectedHorizontals.clear();
      lockedHorizontals.clear();
    }
  }

  final ScrollController chatScrollController = ScrollController();

  void scrollChatToBottom() {
    Future.delayed(const Duration(milliseconds: 250), () {
      if (chatScrollController.hasClients) {
        chatScrollController.animateTo(
          chatScrollController.position.maxScrollExtent,

          duration: const Duration(milliseconds: 700),

          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  String get effectiveState {
    if (selectedState.value == 'Select State' || selectedState.value.isEmpty) {
      return profileController.profile.value?.state ?? '';
    }
    return selectedState.value;
  }

  // Returns true if current state is Maharashtra
  bool get isMaharashtra =>
      effectiveState.trim().toLowerCase() == 'maharashtra';

  // Returns horizontal categories for Reservation (excludes IQ for Maharashtra)

  // Returns horizontal categories for Reservation (excludes IQ/I.Q for Maharashtra)
  List<String> get reservationHorizontals {
    if (isMaharashtra) {
      return horizontalCategoryList
          .where((e) => e != 'IQ' && e != 'I.Q')
          .toList();
    }
    return horizontalCategoryList;
  }

  /// Reservation options to show for the selected state and course.
  List<String> get reservationOptions {
    final profile = profileController.profile.value;
    final state = effectiveState.trim().toLowerCase();
    final primaryState = (profile?.state ?? '').trim().toLowerCase();

    return reservationOptionsFor(
      profileHorizontals: profile?.horizontals ?? const <String>[],
      isPrimaryState: primaryState.isNotEmpty && state == primaryState,
      availableHorizontals: _isQuotaLoaded
          ? horizontalCategoryList.toList()
          : const <String>[],
      availableQuotas: quotaOptions,
    );
  }

  /// Profile reservations apply only in the primary state. NRI is not asked at
  /// signup, so it is offered in any state that has NRI seats, unless NRI can
  /// already be chosen as a quota.
  static List<String> reservationOptionsFor({
    required List<String> profileHorizontals,
    required bool isPrimaryState,
    required List<String> availableHorizontals,
    required List<String> availableQuotas,
  }) {
    bool hasNri(List<String> values) =>
        values.any((value) => value.trim().toUpperCase() == 'NRI');

    final options = isPrimaryState ? [...profileHorizontals] : <String>[];
    if (hasNri(availableHorizontals) &&
        !hasNri(availableQuotas) &&
        !hasNri(options)) {
      options.add('NRI');
    }
    return options;
  }

  /// CHATBOT
  final messages = <ChatMessageModel>[].obs;

  final isBotTyping = false.obs;

  final currentQuestionIndex = 0.obs;

  // Returns true if IQ or I.Q is available for Maharashtra
  bool get showIqQuotaTile =>
      isMaharashtra &&
      (horizontalCategoryList.contains('IQ') ||
          horizontalCategoryList.contains('I.Q'));

  // Returns the actual IQ label from backend for Maharashtra (IQ or I.Q)
  String get iqLabel => horizontalCategoryList.contains('I.Q') ? 'I.Q' : 'IQ';

  /// Returns the available quotas for the currently selected state
  List<String> get availableQuotasForSelectedState {
    final stateKey = stateCategoryMap.keys.firstWhere(
      (k) => k.toLowerCase() == effectiveState.trim().toLowerCase(),
      orElse: () => '',
    );
    final stateData = stateCategoryMap[stateKey];
    final quotas = stateData?.availableQuotas ?? const <String>[];
    if (quotas.isEmpty) return [];

    // Hide duplicate "IQ" / "I.Q." entry when "INSTITUTE QUOTA" is also present
    final hasInstituteQuota = quotas.any(
      (q) => q.trim().toUpperCase() == 'INSTITUTE QUOTA',
    );
    if (!hasInstituteQuota) return quotas;

    return quotas.where((q) {
      final upper = q.trim().toUpperCase();
      return upper != 'IQ' && upper != 'I.Q' && upper != 'I.Q.';
    }).toList();
  }

  bool get hasSelectedCourse {
    final course = selectedCourse.value.trim();
    return course.isNotEmpty && course != 'Select Course';
  }

  /// Quotas depend on all three selections, so they are valid only for these.
  String get _quotaScope => [
    effectiveState,
    selectedCourse.value,
    selectedSpecialty.value,
  ].map((value) => value.trim().toLowerCase()).join('|');

  bool get _isQuotaLoaded => _loadedQuotaScope.value == _quotaScope;

  /// Quotas for the selected state and course. Empty until they are loaded.
  List<String> get quotaOptions => hasSelectedCourse && _isQuotaLoaded
      ? availableQuotasForSelectedState
      : const <String>[];

  /// Says why there is no quota to choose. Null when there is one.
  String? get quotaMessage {
    final state = effectiveState.trim().toUpperCase();
    final primaryState =
        (profileController.profile.value?.state ?? '').trim().toUpperCase();

    return quotaMessageFor(
      hasCourse: hasSelectedCourse,
      isLoaded: _isQuotaLoaded,
      isLoading: isQuotaLoading.value,
      hasQuotas: quotaOptions.isNotEmpty,
      isOtherState:
          primaryState.isNotEmpty &&
          state != primaryState &&
          state != 'MCC' &&
          state != 'AACCC',
    );
  }

  static String? quotaMessageFor({
    required bool hasCourse,
    required bool isLoaded,
    required bool isLoading,
    required bool hasQuotas,
    required bool isOtherState,
  }) {
    if (!hasCourse) return 'Select a course to see its quotas';
    if (!isLoaded) {
      return isLoading
          ? 'Loading quotas...'
          : 'Could not load quotas. Pull down to refresh.';
    }
    if (hasQuotas) return null;
    return isOtherState
        ? 'No quota available for students from other states'
        : 'No quota available for this course';
  }

  Future<void> startChatBot() async {
    messages.clear();

    await addBotMessage("""
Hey ${profileController.profile.value?.user.firstName ?? "Student"} 👋

I analyzed your profile.

🎯 AIR Rank: ${userAir.value}
📚 Category: ${selectedCategory.value}
📍 Home State: ${selectedState.value}

Let's find best colleges for you 🚀
""");

    askStateQuestion();
  }

  Future<void> addBotMessage(
    String text, {
    List<String>? options,
    String? key,
  }) async {
    isBotTyping.value = true;

    await Future.delayed(const Duration(milliseconds: 900));

    isBotTyping.value = false;

    messages.add(
      ChatMessageModel(
        message: text,
        isBot: true,
        options: options,
        questionKey: key,
      ),
    );

    scrollChatToBottom();
  }

  void askInstituteQuestion() {
    final isMcc = effectiveState.trim().toUpperCase() == 'MCC';
    addBotMessage(
      "What type of colleges do you prefer?",
      options: ["Government", isMcc ? "Deemed" : "Private", "Both"],
      key: "institute",
    );
  }

  void askCourseQuestion() {
    addBotMessage(
      "Which course are you interested in?",
      options: currentAvailableCourses.map((e) => e.name).toList(),
      key: "course",
    );
  }

  void askQuotaQuestion() {
    if (!hasSelectedCourse) {
      // The course is not offered in the selected state.
      askCourseQuestion();
      return;
    }

    final message = quotaMessage;
    if (message != null) {
      addBotMessage(message);
      return;
    }

    addBotMessage(
      "Select quota preference",
      options: quotaOptions,
      key: "quota",
    );
  }

  void askStateQuestion() {
    addBotMessage(
      "Which state are you targeting?",
      options: stateList.map((e) => e.name).toList(),
      key: "state",
    );
  }

  Future<void> handleAnswer({
    required String key,
    required String answer,
  }) async {
    addUserMessage(answer);

    /// STATE
    if (key == "state") {
      onStateChanged(answer);

      askInstituteQuestion();
    }
    /// INSTITUTE
    else if (key == "institute") {
      if (answer == "Government") {
        selectedInstituteType.value = "Govt";
      } else if (answer == "Deemed") {
        selectedInstituteType.value = "Deemed";
      } else if (answer == "Private") {
        selectedInstituteType.value = "Pvt";
      } else {
        selectedInstituteType.value = "Both";
      }

      askCourseQuestion();
    }
    /// COURSE
    else if (key == "course") {
      selectedCourse.value = answer;

      await loadStatewiseCategories();
      askQuotaQuestion();
    }
    /// QUOTA
    else if (key == "quota") {
      selectedQuota.value = answer;

      await generatePrediction();
    }
  }

  Future<void> generatePrediction() async {
    await addBotMessage("""
✨ Perfect!

Generating your AI college prediction...
""");

    await fetchPrediction(minimumLoadingDuration: const Duration(seconds: 2));
  }

  void addUserMessage(String text) {
    messages.add(ChatMessageModel(message: text, isBot: false));

    scrollChatToBottom();
  }

  final SubscriptionController subscriptionController =
      Get.find<SubscriptionController>();
  final ProfileController profileController = Get.find<ProfileController>();

  bool get canAccessPrediction => subscriptionController.hasFeature(
    FeatureNames.selectedStateCollegePrediction,
  );

  bool get isFreeUser => !subscriptionController.isSubscribed;

  /// =========================
  /// STORAGE
  /// =========================
  final box = GetStorage();

  /// =========================
  /// LOADING STATES
  /// =========================
  var isInitializing = false.obs;
  var isProfileLoading = false.obs;
  var isPredictionLoading = false.obs;
  var errorMessage = ''.obs;
  var courseError = ''.obs;
  Future<void>? _bootstrapFuture;
  int? _loadedUserId;

  /// =========================
  /// PROFILE DATA
  /// =========================
  var userAir = 0.obs;
  var userMarks = 0.obs;

  /// =========================
  /// GENDER INPUT (MANUAL)
  /// =========================
  var selectedGender = "M".obs;

  final genderList = [
    {"label": "Male", "value": "M"},
    {"label": "Female", "value": "F"},
    {"label": "Other", "value": "Other"},
  ];

  // =========================
  // PREMIUM / FEATURE ACCESS
  // =========================

  /// Helper specifically for prediction (optional, can use canAccessPrediction directly)
  bool get isPredictionUnlocked {
    final unlocked = canAccessPrediction;
    print("ðŸ”¥ Premium Access: $unlocked");
    return unlocked;
  }

  var selectedState = "".obs;
  var selectedCategory = "".obs;
  var selectedCourse = "Select Course".obs;
  var selectedSpecialty = "Select Specialty".obs;
  var selectedSpecialtyId = RxnInt();

  var roundsList = <RoundModel>[].obs;
  var selectedRound = "".obs;
  var selectedRoundId = 0.obs;

  var selectedYear = RxnInt();
  var selectedQuota = "".obs;
  final isQuotaLoading = false.obs;
  final _loadedQuotaScope = "".obs;

  var stateCategoryMap = <String, StateCategoryModel>{}.obs;
  var horizontalCategoryList = <String>[].obs;
  var selectedInstituteType = "Both".obs;

  // var selectedHorizontal = "".obs;
  var selectedHorizontals = <String>[].obs;
  final lockedHorizontals = <String>[].obs;

  var predictionData = Rxn<PredictionData>();
  var recentPredictions = <Map<String, dynamic>>[].obs;

  /// Master lists
  var stateList = <StateModel>[].obs;
  var categoryList = <CategoryModel>[].obs;
  var courseList = <CourseModel>[].obs;
  var specialtyList = <SpecialtyModel>[].obs; // NEW
  var statewisePgCourses = <String, List<CourseModel>>{}.obs;
  final statewiseSelectedCourses = <String, List<CourseModel>>{}.obs;

  List<CourseModel>? _coursesForState(
    Map<String, List<CourseModel>> map,
    String stateName,
  ) {
    final target = stateName.trim().toLowerCase();
    if (target.isEmpty || target == 'select state') return null;
    for (final entry in map.entries) {
      if (entry.key.trim().toLowerCase() == target) {
        return entry.value;
      }
    }
    return null;
  }

  List<CourseModel> get currentAvailableCourses {
    final stateName = effectiveState;
    final stateSelected = _coursesForState(statewiseSelectedCourses, stateName);
    if (profileController.isUGUser) {
      if (stateSelected != null && stateSelected.isNotEmpty) {
        return stateSelected;
      }
      return courseList; // populated with UG courses from loadMasters
    } else {
      final statePg = _coursesForState(statewisePgCourses, stateName);
      if (statePg != null && statePg.isNotEmpty) {
        return statePg;
      }
      if (stateSelected != null && stateSelected.isNotEmpty) {
        return stateSelected;
      }
      return profileController.pgCourseList; // fallback
    }
  }

  static List<String> scopeCourseNamesForState({
    required Iterable<String> userCourseNames,
    required Iterable<String>? stateSelectedCourseNames,
    required Iterable<String>? stateMappedCourseNames,
    required bool isUGUser,
  }) {
    final cleanedUser = userCourseNames
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final cleanedStateSelected = (stateSelectedCourseNames ?? const <String>[])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    if (stateSelectedCourseNames != null && cleanedStateSelected.isEmpty) {
      return const ['Select Course'];
    }

    final baseCourses = cleanedStateSelected.isNotEmpty
        ? cleanedStateSelected
        : cleanedUser;

    final cleanedStateMapped = (stateMappedCourseNames ?? const <String>[])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final List<String> scoped;
    if (!isUGUser && cleanedStateMapped.isNotEmpty) {
      final mappedLower = cleanedStateMapped.map((e) => e.toLowerCase()).toSet();
      scoped = baseCourses
          .where((name) => mappedLower.contains(name.toLowerCase()))
          .toList();
    } else {
      scoped = baseCourses;
    }

    final seen = <String>{};
    final deduped = <String>[];
    for (final name in scoped) {
      final key = name.toLowerCase();
      if (seen.add(key)) {
        deduped.add(name);
      }
    }

    return ['Select Course', ...deduped];
  }

  List<String> get availableCourseDropdownItems {
    final p = profileController.profile.value;
    final profileCourse = p?.course?.trim() ?? '';
    final predictionCourses = p?.predictionCourses ?? const <String>[];
    final purchasedCourses = subscriptionController.purchasedCourseNames;

    final userCourses = <String>[
      if (predictionCourses.isNotEmpty)
        ...predictionCourses
      else if (profileCourse.isNotEmpty)
        profileCourse,
      ...purchasedCourses,
    ];

    final stateName = effectiveState;
    final stateSelected = _coursesForState(statewiseSelectedCourses, stateName);
    final statePg = _coursesForState(statewisePgCourses, stateName);

    return scopeCourseNamesForState(
      userCourseNames: userCourses,
      stateSelectedCourseNames: stateSelected?.map((c) => c.name),
      stateMappedCourseNames: statePg?.map((c) => c.name),
      isUGUser: profileController.isUGUser,
    );
  }

  void _logPredictionRequest(Map<String, dynamic> requestBody) {
    final pretty = const JsonEncoder.withIndent('  ').convert(requestBody);
    print("========== PREDICTION REQUEST (OUTGOING) ==========");
    print(pretty);
    print("===================================================");
  }

  String _getFormattedHorizontal() {
    if (selectedHorizontals.isEmpty) {
      return "";
    }

    final cleaned = selectedHorizontals
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    return cleaned.join(",");
  }

  void handleHorizontalSelection(String label) {
    /// LOCKED ITEMS
    if (lockedHorizontals.contains(label)) {
      AppSnackbar.show(
        "Locked Reservation",
        "This reservation category is synced from your profile.",
      );

      return;
    }

    /// REMOVE
    if (selectedHorizontals.contains(label)) {
      selectedHorizontals.remove(label);
    } else {
      /// LIMIT 2
      if (selectedHorizontals.length >= 2) {
        AppSnackbar.show(
          "Limit Reached",
          "You can select only 2 reservation categories.",
        );

        return;
      }

      selectedHorizontals.add(label);
    }

    /// FORCE UPDATE
    selectedHorizontals.refresh();

    print("🔥 Selected Horizontals: $selectedHorizontals");
  }

  String _getFormattedQuota() {
    // If user did not select quota (value is empty or only whitespace), send empty string
    if (selectedQuota.value.trim().isEmpty) {
      return "";
    }
    // If IQ is selected, send Management Quota
    // if (selectedHorizontals.contains("IQ")) {
    //   return "Management Quota";
    // }
    // Otherwise, send the selected qu ota value
    return selectedQuota.value.trim();
  }

  String _getFormattedInstituteType() {
    switch (selectedInstituteType.value) {
      case "Govt":
        return "govt";
      case "Pvt":
        return "private";
      case "Deemed":
        return "deemed";
      case "Both":
        return "both";
      default:
        return "";
    }
  }

  int _stateCategoriesRequestId = 0;

  /// Finds a course's id by its name. Never falls back to another course's id,
  /// because that would load the wrong quotas.
  int? _courseIdFor(String courseName) {
    final target = courseName.trim().toLowerCase();
    final course = [
      ...currentAvailableCourses,
      ...profileController.ugCourseList,
      ...profileController.pgCourseList,
    ].firstWhereOrNull((c) => c.name.trim().toLowerCase() == target);
    if (course != null) return course.id;

    final profile = profileController.profile.value;
    final profileCourse = profile?.predictionCourseSpecialties
        ?.firstWhereOrNull((c) => c.courseName.trim().toLowerCase() == target);
    if (profileCourse != null) return profileCourse.courseId;

    return profile?.course?.trim().toLowerCase() == target
        ? profile?.courseId
        : null;
  }

  /// Loads the state list and the quotas for the selected state and course.
  /// The requests start at once, but [applyAfter] must finish before their
  /// results are used.
  Future<void> loadStatewiseCategories({
    bool showGlobalNetworkError = false,
    bool forceRefresh = false,
    Future<void>? applyAfter,
  }) async {
    final requestId = ++_stateCategoriesRequestId;
    final userId = _loadedUserId;
    final scope = _quotaScope;
    isQuotaLoading.value = true;
    try {
      // 1. Request ALL states (refresh when forced or empty)
      final allStatesRequest = forceRefresh || stateList.isEmpty
          ? StateCategoryApiService.getStateCategories(
              showGlobalNetworkError: false,
              forceRefresh: forceRefresh,
            )
          : null;

      // 2. Fetch specific quotas & categories for selected state, course and specialty
      final selectedCourseName = selectedCourse.value;
      int? courseId;
      int? specialtyId;

      if (selectedCourseName != 'Select Course' && selectedCourseName.isNotEmpty) {
        final course = currentAvailableCourses.firstWhereOrNull(
          (c) => c.name.trim().toLowerCase() == selectedCourseName.trim().toLowerCase(),
        );
        courseId = _courseIdFor(selectedCourseName);

        specialtyId = selectedSpecialtyId.value;
        if (specialtyId == null &&
            selectedSpecialty.value.isNotEmpty &&
            selectedSpecialty.value != 'Select Specialty') {
          if (course != null) {
            final spec = course.specialties.firstWhereOrNull((s) => s.name == selectedSpecialty.value);
            specialtyId = spec?.id;
          }
          if (specialtyId == null) {
            final profileSpecs = profileController.profile.value?.predictionCourseSpecialties ?? [];
            for (final cs in profileSpecs) {
              final spec = cs.specialties.firstWhereOrNull((s) => s.specialtyName == selectedSpecialty.value);
              if (spec != null) {
                specialtyId = spec.id;
                break;
              }
            }
          }
        }
      }

      final currentState = effectiveState.trim();
      List<String>? statesParam;
      if (currentState.isNotEmpty && currentState != 'Select State') {
        statesParam = [currentState];
      }

      final selectionRequest = StateCategoryApiService.getStateCategories(
        states: statesParam,
        courseId: courseId,
        specialtyId: specialtyId,
        showGlobalNetworkError: showGlobalNetworkError,
        forceRefresh: forceRefresh,
      );

      if (applyAfter != null) await applyAfter;

      if (allStatesRequest != null) {
        final List<StateCategoryModel> allStatesData =
            (await allStatesRequest)['categories'] ?? [];
        // Skip it if another student has logged in since the request started
        if (allStatesData.isNotEmpty && userId == _loadedUserId) {
          stateList.value = allStatesData
              .map((e) => StateModel(id: 0, name: e.state))
              .toList();
          for (final item in allStatesData) {
            // The selected state has its own entry for the selected course
            if (item.state.toLowerCase() == effectiveState.trim().toLowerCase()) {
              stateCategoryMap.putIfAbsent(item.state, () => item);
            } else {
              stateCategoryMap[item.state] = item;
            }
          }
        }
      }

      final responseMap = await selectionRequest;

      // Discard response if a newer request was dispatched while this was in-flight
      if (requestId != _stateCategoriesRequestId) {
        return;
      }

      final List<StateCategoryModel> data = responseMap['categories'] ?? [];
      final List rawSelectedCourses = responseMap['selected_courses'] ?? [];

      if (rawSelectedCourses.isNotEmpty) {
        final masterCourses = [
          ...profileController.pgCourseList,
          ...profileController.ugCourseList,
          ...courseList,
        ];

        final fetchedSelectedCourses = rawSelectedCourses
            .whereType<Map<String, dynamic>>()
            .map((e) {
              final parsed = CourseModel.fromJson(e);
              if (parsed.specialties.isEmpty) {
                final match = masterCourses.firstWhereOrNull(
                  (c) =>
                      c.id == parsed.id ||
                      c.name.trim().toLowerCase() ==
                          parsed.name.trim().toLowerCase(),
                );
                if (match != null && match.specialties.isNotEmpty) {
                  return CourseModel(
                    id: parsed.id,
                    name: parsed.name,
                    category: parsed.category,
                    specialties: match.specialties,
                  );
                }
              }
              return parsed;
            })
            .toList();

        if (currentState.isNotEmpty && currentState != 'Select State') {
          statewiseSelectedCourses[currentState.toLowerCase()] =
              fetchedSelectedCourses;
        }
        if (fetchedSelectedCourses.isNotEmpty) {
          courseList.assignAll(fetchedSelectedCourses);
        }
      } else if (responseMap.containsKey('selected_courses') &&
          currentState.isNotEmpty &&
          currentState != 'Select State') {
        statewiseSelectedCourses[currentState.toLowerCase()] = <CourseModel>[];
      }

      // Update stateCategoryMap with the specific quotas & categories for this state/course
      // Note: stateList is NEVER modified here, so all states remain visible in the dropdown
      for (var item in data) {
        stateCategoryMap[item.state] = item;
      }

      // An empty response means the request failed, so keep the current quota
      if (responseMap.containsKey('categories')) {
        _loadedQuotaScope.value = scope;

        // Reset selected quota if it's not in the new state/course quotas
        if (!availableQuotasForSelectedState.contains(selectedQuota.value)) {
          selectedQuota.value = "";
        }
      }

      final matchedState = stateList.firstWhere(
        (state) => state.name.toLowerCase() == selectedState.value.toLowerCase(),
        orElse: () => StateModel(id: 0, name: ''),
      );
      if (selectedState.value != 'Select State' && matchedState.name.isEmpty) {
        selectedState.value = "Select State";
      } else if (matchedState.name.isNotEmpty) {
        selectedState.value = matchedState.name;
      }

      if (effectiveState.isNotEmpty) {
        updateCategoriesByState(effectiveState, preserveExistingCategory: true);
      }
      // Do not send NRI when it is no longer shown for this state and course
      if (!reservationOptions.contains('NRI')) {
        selectedHorizontals.remove('NRI');
      }
      _syncInstituteTypeWithState();
      _syncCourseWithState();

      // The selected state is no longer available, so the page is back on the
      // primary state and needs that state's quotas.
      if (hasSelectedCourse &&
          effectiveState.trim().toLowerCase() != currentState.toLowerCase()) {
        await loadStatewiseCategories(forceRefresh: forceRefresh);
      }
    } catch (e) {
      print("❌ Failed to load statewise categories: $e");
    } finally {
      if (requestId == _stateCategoriesRequestId) isQuotaLoading.value = false;
    }
  }

  void updateCategoriesByState(
    String state, {
    bool preserveExistingCategory = false,
  }) {
    final stateKey = stateCategoryMap.keys.firstWhere(
      (k) => k.toLowerCase() == state.trim().toLowerCase(),
      orElse: () => '',
    );
    final data = stateCategoryMap[stateKey];
    if (data == null) return;

    final previousCategory = selectedCategory.value.trim();

    /// Update categories
    categoryList.value = data.availableCategories
        .asMap()
        .entries
        .map(
          (entry) =>
              CategoryModel(id: entry.key, name: entry.value, totalSeats: 0),
        )
        .toList();

    /// Update horizontal categories
    horizontalCategoryList.value = data.availableHorizontalCategories;

    /// Keep profile/user selected category when possible.
    if (preserveExistingCategory && previousCategory.isNotEmpty) {
      final exists = categoryList.any((e) => e.name == previousCategory);
      selectedCategory.value = exists
          ? previousCategory
          : (categoryList.isNotEmpty ? categoryList.first.name : "");
    } else {
      selectedCategory.value = categoryList.isNotEmpty
          ? categoryList.first.name
          : "";
    }

    /// Preserve already selected horizontals
    final currentSelections = List<String>.from(selectedHorizontals);

    selectedHorizontals.clear();

    /// Restore locked horizontals
    selectedHorizontals.addAll(lockedHorizontals);

    /// Restore previous selections
    for (final item in currentSelections) {
      if (!selectedHorizontals.contains(item) &&
          horizontalCategoryList.contains(item)) {
        selectedHorizontals.add(item);
      }
    }
  }

  void _syncInstituteTypeWithState() {
    final isMcc = effectiveState.trim().toUpperCase() == 'MCC';
    if (isMcc && selectedInstituteType.value == 'Pvt') {
      selectedInstituteType.value = 'Deemed';
    } else if (!isMcc && selectedInstituteType.value == 'Deemed') {
      selectedInstituteType.value = 'Pvt';
    }
  }

  void _syncCourseWithState() {
    final validItems = availableCourseDropdownItems;
    final current = selectedCourse.value.trim();
    if (current.isEmpty || current == 'Select Course') return;
    final matched = validItems.firstWhereOrNull(
      (item) => item != 'Select Course' && item.toLowerCase() == current.toLowerCase(),
    );
    if (matched == null) {
      selectedCourse.value = 'Select Course';
      selectedSpecialty.value = 'Select Specialty';
      selectedSpecialtyId.value = null;
      courseError.value = '';
    } else if (matched != selectedCourse.value) {
      selectedCourse.value = matched;
    }
  }

  void onStateChanged(String state) {
    selectedState.value = state;
    _syncInstituteTypeWithState();
    _syncCourseWithState();

    // 1. Instant Cache Hit: Immediately update categories & quotas if this state exists in memory cache
    final targetState = effectiveState.trim();
    if (targetState.isNotEmpty && targetState != 'Select State') {
      final stateKey = stateCategoryMap.keys.firstWhere(
        (k) => k.toLowerCase() == targetState.toLowerCase(),
        orElse: () => '',
      );
      if (stateKey.isNotEmpty) {
        updateCategoriesByState(targetState, preserveExistingCategory: true);

        // Reset selected quota if it's not valid for this state's cached quotas
        final currentQuotas = availableQuotasForSelectedState;
        if (selectedQuota.value.isNotEmpty &&
            currentQuotas.isNotEmpty &&
            !currentQuotas.contains(selectedQuota.value)) {
          selectedQuota.value = "";
        }
      }
    }

    // 2. Background sync without forcing refresh (uses TTL cache if valid, otherwise refreshes silently)
    loadStatewiseCategories(forceRefresh: false);
  }

  void loadRecentPredictions() {
    final List? recent = box.read("recent_predictions");
    recentPredictions.assignAll(
      (recent ?? []).whereType<Map<String, dynamic>>(),
    );
  }

  @override
  void onInit() {
    super.onInit();

    selectedYear.value = DateTime.now().year;
    loadRecentPredictions();
  }

  Future<void> ensureBootstrap({bool forceRefresh = false}) async {
    final inFlight = _bootstrapFuture;
    if (!forceRefresh && inFlight != null) {
      return inFlight;
    }

    final future = initializePredictionInputs(forceRefresh: forceRefresh);
    _bootstrapFuture = future;

    try {
      await future;
    } finally {
      if (identical(_bootstrapFuture, future)) {
        _bootstrapFuture = null;
      }
    }
  }

  Future<void> initializePredictionInputs({bool forceRefresh = false}) async {
    if (isInitializing.value && !forceRefresh) return;

    final hadProfile = profileController.profile.value != null;
    final isNewUser =
        _loadedUserId != null &&
        _loadedUserId != profileController.profile.value?.user.id;
    if (isNewUser) _clearStateData();

    // Data from an earlier visit is shown at once and refreshed behind it, so
    // only the first load blocks the page.
    final isFirstLoad = stateList.isEmpty;
    if (isFirstLoad) isInitializing.value = true;

    try {
      if (!hadProfile) await fetchUserProfile();
      _loadedUserId = profileController.profile.value?.user.id;
      syncWithProfile(profileController, forceReset: isNewUser);

      final profileRefresh = hadProfile
          ? profileController.refreshProfileOnly().catchError((Object e) {
              print("Failed to refresh profile: $e");
            })
          : null;

      // These do not depend on each other, so they load together.
      final lookups = Future.wait([
        loadMasters(forceRefresh: forceRefresh),
        _loadSubscriptionCourses(),
      ]);
      await loadStatewiseCategories(
        forceRefresh: forceRefresh || !isFirstLoad,
        applyAfter: lookups,
      );
      isInitializing.value = false;

      if (profileRefresh != null) {
        await profileRefresh;
        await _applyRefreshedProfile();
      }
    } finally {
      isInitializing.value = false;
    }
  }

  /// Removes the previous student's data after a different login.
  void _clearStateData() {
    _stateCategoriesRequestId++;
    _loadedUserId = null;
    _loadedQuotaScope.value = "";
    isQuotaLoading.value = false;
    stateList.clear();
    stateCategoryMap.clear();
    statewiseSelectedCourses.clear();
    categoryList.clear();
    horizontalCategoryList.clear();
    courseList.clear();
  }

  Future<void> _loadSubscriptionCourses() async {
    try {
      await profileController.ensureMasterMappings();
      final subCtrl = Get.isRegistered<SubscriptionController>()
          ? Get.find<SubscriptionController>()
          : Get.put(SubscriptionController());
      await subCtrl.loadStates();
    } catch (e) {
      print("Failed to load subscription courses: $e");
    }
  }

  /// Shows profile changes made elsewhere, such as in Admin, without undoing
  /// what the student has already picked on this page.
  Future<void> _applyRefreshedProfile() async {
    if (profileController.profile.value?.user.id != _loadedUserId) return;

    final previousScope = _quotaScope;
    final gender = selectedGender.value;
    final reservations = selectedHorizontals.toList();

    syncWithProfile(profileController);
    selectedGender.value = gender;
    selectedHorizontals.assignAll(reservations);

    if (_quotaScope != previousScope) {
      await loadStatewiseCategories(forceRefresh: true);
    }
  }

  Future<void> refreshPageData() async {
    await ensureBootstrap(forceRefresh: true);
  }

  // FETCH USER PROFILE
  Future<void> fetchUserProfile() async {
    final received = Completer<void>();
    final worker = ever(profileController.profile, (profile) {
      if (profile != null && !received.isCompleted) received.complete();
    });

    try {
      isProfileLoading.value = true;
      errorMessage.value = '';

      // ensureLoaded also waits for plans and history, which this page does not
      // need, so continue as soon as the profile itself arrives.
      await Future.any([received.future, profileController.ensureLoaded()]);
    } on AppException catch (e) {
      errorMessage.value = e.message;
      AppSnackbar.show("Error", e.message);
    } catch (e) {
      errorMessage.value = "Failed to load profile";
      AppSnackbar.show("Error", "Unable to fetch profile");
    } finally {
      worker.dispose();
      isProfileLoading.value = false;
    }
  }

  // =====================================================
  // VALIDATE INPUT
  // =====================================================
  bool _validateInputs() {
    bool isValid = true;

    if (selectedCourse.value.trim().isEmpty ||
        selectedCourse.value == 'Select Course') {
      courseError.value = "Please select a course";
      isValid = false;
    } else {
      courseError.value = "";
    }

    bool hasSpecialties = false;
    final targetList = currentAvailableCourses.isNotEmpty
        ? currentAvailableCourses
        : (profileController.isPGUser
            ? profileController.pgCourseList
            : profileController.ugCourseList);
    for (final course in targetList) {
      if (course.name.trim().toLowerCase() ==
          selectedCourse.value.trim().toLowerCase()) {
        if (course.specialties.isNotEmpty) hasSpecialties = true;
        break;
      }
    }

    final specialtyVal = selectedSpecialty.value.trim();
    final isInvalidSpecialty = specialtyVal.isEmpty ||
        specialtyVal == 'Select Specialty' ||
        specialtyVal.contains('No Specialty Added') ||
        specialtyVal.contains('Add Specialty');

    if (hasSpecialties && isInvalidSpecialty) {
      AppSnackbar.show(
        "Specialty Required",
        "Please select a valid specialty for ${selectedCourse.value} before proceeding.",
      );
      isValid = false;
    }

    if (userAir.value == 0) {
      AppSnackbar.show("Error", "AIR not found in profile");
      isValid = false;
    }

    final quotaProblem = quotaMessage;
    if (quotaProblem != null || selectedQuota.value.trim().isEmpty) {
      AppSnackbar.show("Error", quotaProblem ?? "Please select quota");
      isValid = false;
    }

    if (effectiveState.trim().isEmpty ||
        selectedCategory.value.trim().isEmpty ||
        selectedYear.value == null) {
      AppSnackbar.show("Error", "Please fill all required fields");
      isValid = false;
    }

    return isValid;
  }

  // =====================================================
  // FETCH PREDICTION
  // =====================================================
  Future<void> fetchPrediction({
    Duration minimumLoadingDuration = Duration.zero,
  }) async {
    final startedAt = DateTime.now();
    final instituteType = _getFormattedInstituteType();
    final formattedQuota = _getFormattedQuota();

    if (!_validateInputs()) return;

    try {
      isPredictionLoading.value = true;
      errorMessage.value = '';

      /// ðŸ”¥ CLEAN REQUEST BODY (remove nulls)
      final formattedHorizontal = _getFormattedHorizontal();

      final requestBody = {
        "year": selectedYear.value,
        "rank": userAir.value,
        "marks": userMarks.value,
        "course": selectedCourse.value.trim(),
        "course_level": profileController.isPGUser ? "PG" : "UG",
        if (selectedSpecialty.value.isNotEmpty &&
            selectedSpecialty.value != 'Select Specialty')
          "specialty": selectedSpecialty.value.trim(),
        "state": effectiveState.trim(),
        "category": selectedCategory.value.trim(),
        "gender": selectedGender.value,
        // if (isPwd.value) "pwd": true,
        // if (isDefence.value) "defence": "DEFENCE",
        // if (isMinority.value) "minority": true,
        // if (isOrphan.value) "orphan": true,
        // if (isHillyArea.value) "hilly_area": true,
        "horizontal": formattedHorizontal,

        if (instituteType.isNotEmpty) "institute_type": instituteType,
        if (formattedQuota.isNotEmpty) "quota": formattedQuota,
      };
      print("Selected Horizontals: $selectedHorizontals");
      print("Formatted Horizontal: $formattedHorizontal");

      _logPredictionRequest(requestBody);

      final data = await PredictionService.fetchPrediction(requestBody);

      print("ðŸ“¦ FULL RESPONSE OBJECT: $data");

      try {
        print("ðŸ“¦ RESPONSE JSON: ${jsonEncode(data)}");
      } catch (e) {
        print("âš ï¸ Cannot convert to JSON: $e");
      }

      predictionData.value = data;

      if (data.message != null) {
        print('API Message: \\${data.message}');
      }

      box.write("last_prediction", requestBody);

      // Save recent predictions (keep only last 2)
      List recent = box.read("recent_predictions") ?? [];
      // Add new prediction to the start
      recent.insert(0, requestBody);
      // Remove duplicates (by year, rank, state, category, course, quota, etc.)
      final seen = <String>{};
      recent = recent.where((p) {
        final key =
            "${p['year']}_${p['rank']}_${p['state']}_${p['category']}_${p['course']}_${p['quota']}";
        if (seen.contains(key)) return false;
        seen.add(key);
        return true;
      }).toList();
      // Keep only the last 2
      if (recent.length > 2) recent = recent.sublist(0, 2);
      box.write("recent_predictions", recent);
      recentPredictions.assignAll(recent.whereType<Map<String, dynamic>>());

      /// Get recent predictions (returns List<Map>)

      /// ðŸ”¥ HANDLE PRIVATE FALLBACK
      // if (data.noChanceInHomeState) {
      //   AppSnackbar.show(
      //     "No Government College",
      //     "Showing Private College Suggestions",
      //     snackPosition: SnackPosition.BOTTOM,
      //   );
      // } else {
      //   AppSnackbar.show(
      //     "Success",
      //     "Government Colleges Found",
      //     snackPosition: SnackPosition.BOTTOM,
      //   );
      // }

      final elapsed = DateTime.now().difference(startedAt);
      final remainingDelay = minimumLoadingDuration - elapsed;
      if (!remainingDelay.isNegative && remainingDelay > Duration.zero) {
        await Future.delayed(remainingDelay);
      }

      /// Navigate AFTER data is ready
      Get.to(() => AiPredictionResultView(predictionData: data));
    } on AppException catch (e) {
      print("Prediction Error: $e");

      errorMessage.value = e.message;

      AppSnackbar.show("Error", e.message, snackPosition: SnackPosition.BOTTOM);
    } catch (e) {
      print("Prediction Error: $e");

      errorMessage.value = "Prediction failed";

      AppSnackbar.show(
        "Error",
        "Unable to fetch prediction",
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      isPredictionLoading.value = false;
    }
  }

  List<Map<String, dynamic>> getRecentPredictions() {
    return recentPredictions.toList();
  }

  Future<void> loadMasters({
    bool showGlobalNetworkError = false,
    bool forceRefresh = false,
  }) async {
    try {
      final data = await RegisterMasterApi().fetchMasters(
        showGlobalNetworkError: showGlobalNetworkError,
        forceRefresh: forceRefresh,
      );

      /// State dropdown should come from statewise-availability only.
      if (categoryList.isEmpty) categoryList.value = data['categories'];

      /// Courses dropdown should come from backend masters based on user profile.
      List<CourseModel> fetchedCourses = [];
      if (profileController.isUGUser) {
        fetchedCourses = data['courses_for_ug'] as List<CourseModel>? ?? [];
      } else {
        final pgCourses = data['courses']?['PG'] as Map<String, dynamic>? ?? {};
        for (final level in pgCourses.values) {
          if (level is List) {
            fetchedCourses.addAll(level.whereType<CourseModel>());
          }
        }
      }
      courseList.assignAll(fetchedCourses);
      statewisePgCourses.value =
          data['statewise_courses_for_pg'] as Map<String, List<CourseModel>>? ??
          {};

      print("🔍 [LOAD MASTERS LOG]");
      print("  - Is UG User: ${profileController.isUGUser}");
      print("  - Fetched UG Master Courses count: ${fetchedCourses.length}");
      print("  - Fetched UG Master Courses list: ${fetchedCourses.map((e) => e.name).toList()}");
    } on AppException catch (e) {
      AppSnackbar.show("Error", e.message);
    } catch (e) {
      AppSnackbar.show("Error", "Failed to load master data");
    }
  }

  void goToPremium() {
    Get.toNamed(AppRoutes.subscription);
  }

  void setSelectedRound(String value) {
    final round = roundsList.firstWhereOrNull((e) => e.roundName == value);
    if (round != null) {
      selectedRound.value = round.roundName;
      selectedRoundId.value = round.id; // 🔥 important
    }
  }
}
