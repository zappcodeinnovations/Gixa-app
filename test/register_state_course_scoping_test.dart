import 'package:Gixa/Modules/register/controller/register_controller.dart';
import 'package:Gixa/Modules/register/model/register_request.dart';
import 'package:Gixa/commonmodels/course_model.dart';
import 'package:Gixa/commonmodels/horizontal_categories_model.dart';
import 'package:Gixa/commonmodels/specialty_model.dart';
import 'package:Gixa/commonmodels/state_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  group('RegisterController options & reservation scoping', () {
    late RegisterController controller;
    late StateModel mcc;
    late StateModel maharashtra;
    late StateModel haryana;

    setUp(() {
      controller = RegisterController();
      mcc = StateModel(id: 47, name: 'MCC');
      maharashtra = StateModel(id: 1, name: 'Maharashtra');
      haryana = StateModel(id: 18, name: 'Haryana');

      final mbbs = CourseModel.fromJson({'id': 44, 'name': 'MBBS'});
      final bams = CourseModel.fromJson({'id': 54, 'name': 'BAMS'});
      controller.ugCourseList.assignAll([mbbs, bams]);

      final md = CourseModel.fromJson({'id': 220, 'name': 'M.D.'});
      final ms = CourseModel.fromJson({'id': 223, 'name': 'M.S.'});
      controller.pgCourseList.assignAll([md, ms]);
    });

    tearDown(() {
      controller.onClose();
    });

    test('filters UG and PG courses by selected state lists', () {
      controller.selectedState.value = maharashtra;
      controller.onCourseLevelSelected(CourseLevel.ug);
      expect(
        controller.availableCourses.map((c) => c.name).toList(),
        ['MBBS', 'BAMS'],
      );

      controller.onCourseLevelSelected(CourseLevel.pg);
      expect(
        controller.availableCourses.map((c) => c.name).toList(),
        ['M.D.', 'M.S.'],
      );
    });

    test('filters Female-only reservations by selected gender and clears hidden answers', () {
      controller.allStateReservations.assignAll([
        HorizontalReservationModel.fromJson({
          'code': 'PWD',
          'question': 'Are you a PWD candidate?',
          'description': 'Persons with disability',
          'gender': null,
        }),
        HorizontalReservationModel.fromJson({
          'code': 'WOMEN',
          'question': 'Do you want to apply under female reservation?',
          'description': 'Female reservation',
          'gender': 'Female',
        }),
      ]);

      controller.onGenderSelected('Male');
      expect(
        controller.horizontalReservations.map((r) => r.reservationCode).toList(),
        ['PWD'],
      );

      controller.onGenderSelected('Female');
      expect(
        controller.horizontalReservations.map((r) => r.reservationCode).toList(),
        ['PWD', 'WOMEN'],
      );

      controller.toggleHorizontalCategory('WOMEN', true);
      controller.toggleHorizontalCategory('PWD', true);
      expect(controller.formattedReservationsForRequest, 'WOMEN,PWD');

      controller.onGenderSelected('Male');
      expect(controller.formattedReservationsForRequest, 'PWD');
    });

    test('omits reservations in RegisterStudentRequest.toJson when all answers are No', () {
      expect(controller.formattedReservationsForRequest, isNull);

      final requestWithoutReservations = RegisterStudentRequest(
        email: 'a@b.com',
        password: '123',
        firstName: 'A',
        lastName: 'B',
        username: '9999999999',
        mobileNumber: '9999999999',
        allIndiaRank: 100,
        neetScore: 600,
        tenthPercentage: 0,
        twelthPercentage: 0,
        twelthPcb: 0,
        category: 155,
        state: 1,
        course: 220,
        gender: 'Female',
        caste: 'EWS',
        nationality: 'Indian',
        dateOfBirth: '',
        address: '',
        physicalDisability: false,
        reservations: controller.formattedReservationsForRequest,
      );

      expect(requestWithoutReservations.toJson().containsKey('reservations'), isFalse);
    });

    test('excludes MCC and AACCC from registration state dropdown', () {
      final aaccc = StateModel(id: 64, name: 'AACCC');
      final filtered = RegisterController.filterRegistrationStates([
        mcc,
        maharashtra,
        aaccc,
        haryana,
      ]);

      expect(
        filtered.map((s) => s.name).toList(),
        ['Maharashtra', 'Haryana'],
      );
    });

    test('only requires specialty when PG course has specialties', () {
      controller.onCourseLevelSelected(CourseLevel.pg);
      controller.selectedCourse.value = CourseModel(
        id: 220,
        name: 'M.D.',
        specialties: const [],
      );
      expect(controller.shouldShowSpecialty, isFalse);

      controller.selectedCourse.value = CourseModel(
        id: 220,
        name: 'M.D.',
        specialties: [SpecialtyModel(id: 1, name: 'General Medicine')],
      );
      expect(controller.shouldShowSpecialty, isTrue);
    });
  });
}
