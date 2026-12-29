# Create Account (Sign Up) — Complete App & Backend Flow Documentation

**Date:** 28/12/2026  
**Project:** GIXA Mobile App (`d:\Flutter_project\edu_track`)  
**Base URL:** `https://admin.gixa.in` (`lib/common/api.dart`)

> **Verification Note:** Every API endpoint, JSON key, visibility condition, and fallback described in this document has been directly verified against the live app source code (`register_page.dart`, `register_controller.dart`, `register_master_api.dart`, `register_request.dart`, `register_response.dart`, `course_model.dart`, `specialty_model.dart`, `category_model.dart`, `state_model.dart`, `horizontal_categories_model.dart`, `profile_model.dart`) and the live Postman response from `GET https://admin.gixa.in/api/student/register/options/?state_id=1`.

---

## 1. End-to-End Sign Up API Flow

```text
[1] User opens Create Account screen (RegisterPage -> RegisterController.onInit -> loadMasters)
     │
     ▼
    GET https://admin.gixa.in/api/student/register/options/   (No auth required)
     ├─ Populates: State * dropdown (excluding MCC & AACCC on app side)
     ├─ Populates: Gender * dropdown (genders[])
     └─ Loads:     course_levels[]

[2] User selects or changes State * (RegisterController.updateCategoriesByState)
     │  - Clears: selectedCategory, selectedCourseName, selectedCourseCategory,
     │            selectedCourse, selectedSpecialty, and all reservation answers.
     ▼
    GET https://admin.gixa.in/api/student/register/options/?state_id=<state.id>
     ├─ Populates: Category * dropdown (data.categories[])
     ├─ Populates: Special Reservation Eligibility questions (data.reservations[])
     │             (filtered dynamically by selected Gender *)
     └─ Populates: Course * options (data.courses.UG / data.courses.PG)

[3] User selects Gender *, Course Level *, Course *, (Course Category * & Specialty * if PG has them)
     │
     ▼
[4] User taps "Complete Registration" (RegisterPage._submit -> RegisterController.register)
     │
     ▼
    POST https://admin.gixa.in/api/student/register/
     ├─ Sends state (ID), category (ID), course (ID), specialty (ID, if shown/selected),
     │  gender, reservations ("DEFENCE,PWD" — omitted if all answers are "No"), etc.
     └─ Returns access/refresh tokens + user (including user.reservations[])

[5] Subsequent Profile Fetch
     │
     ▼
    GET https://admin.gixa.in/api/student/profile/
     └─ Returns profile including reservations[]
```

---

## 2. Which Input Fields Depend on Backend APIs (and Why Any Field Hides)

| Screen Section | Input Field | Required | Backend API & JSON Source | App Visibility / Behaviour Condition |
| :--- | :--- | :--- | :--- | :--- |
| **Personal** | First Name, Last Name, Email, Nationality | Yes (Email/Names) | None (User input) | Always shown. |
| **Personal** | **Gender \*** | Yes | `GET /api/student/register/options/` → `data.genders[]` | Populated from `genders[]` (defaults to `['Male', 'Female', 'Other']` if empty). Changing Gender re-filters `reservations[]` and clears hidden answers. |
| **Academic** | NEET Score, All India Rank (AIR) | Yes | Optional rank prediction API (`NeetRankService.getRank`) | Always shown. |
| **Preferences** | **State \*** | Yes | `GET /api/student/register/options/` → `data.states[]` (`id`, `name`) | Always shown. App filters out `MCC` and `AACCC` (`RegisterController.filterRegistrationStates`). Selecting a State triggers `?state_id=<id>`. |
| **Preferences** | **Category \*** | Yes | `GET /api/student/register/options/?state_id=<id>` → `data.categories[]` (`id`, `name`) | Empty until a State is selected. Does **not** auto-select the first category. |
| **Reservation** | **Special Reservation Eligibility** (Yes/No radio list) | Optional | `GET /api/student/register/options/?state_id=<id>` → `data.reservations[]` (`code`, `question`, `description`, `gender`) | **Hidden if `reservations[]` is empty.** Each item shows `question` + `description` below it. If `item.gender == "Female"`, shown **only** when Female is selected; if `item.gender == null`, shown to everyone. Max 2 `"Yes"` selections allowed (`RegisterController.toggleHorizontalCategory`). |
| **Preferences** | **Course Level \*** | Yes | `CourseLevel.ug` / `CourseLevel.pg` (`data.course_levels[]`) | Always shown. Switching resets Course, Course Category, and Specialty. |
| **Preferences** | **Course \*** | Yes | `GET /api/student/register/options/?state_id=<id>` → `data.courses.UG[]` or `data.courses.PG[]` | Empty until **both State and Course Level** are selected. Deduplicates course names via `uniqueCourseNames`. |
| **Preferences** | **Course Category \*** (`Clinical` / `Non-Clinical` / `Para-Clinical`) | Conditional | `data.courses.PG[].category` | **Shown ONLY when** `Course Level == PG` **AND** `availableCourseCategories.isNotEmpty` (i.e. selected Course has non-empty `category` values in `courses.PG`). **Currently hidden because `category` is missing in API response.** |
| **Preferences** | **Specialty \*** | Conditional | `data.courses.PG[].specialties[]` (`id`, `specialty_name`) | **Shown ONLY when** `Course Level == PG` **AND** `selectedCourse.specialties.isNotEmpty`. **Currently hidden because `specialties` is missing in API response.** |

---

## 3. Live Postman Response Observed vs. Missing Data

### Actual Live Response (`GET https://admin.gixa.in/api/student/register/options/?state_id=1` — Maharashtra)

```json
{
    "status": true,
    "data": {
        "state": { "id": 1, "name": "Maharashtra" },
        "categories": [
            { "id": 155, "name": "EWS" },
            { "id": 160, "name": "NTB" },
            { "id": 161, "name": "NTC" },
            { "id": 162, "name": "NTD" },
            { "id": 156, "name": "OBC" },
            { "id": 154, "name": "OPEN" },
            { "id": 163, "name": "SBC" },
            { "id": 157, "name": "SC" },
            { "id": 164, "name": "SEBC" },
            { "id": 166, "name": "SOBC" },
            { "id": 158, "name": "ST" },
            { "id": 159, "name": "VJA" }
        ],
        "reservations": [
            { "code": "DEFENCE", "question": "Do you belong to DEFENCE category?", "description": "Defence reservation", "gender": null },
            { "code": "HA", "question": "Do you belong to HA category?", "description": "HA", "gender": null },
            { "code": "MKB", "question": "Do you belong to MKB category?", "description": "Maharashtra Karnataka Border", "gender": null },
            { "code": "ORPHAN", "question": "Do you belong to ORPHAN category?", "description": "Orphan reservation", "gender": null },
            { "code": "PWD", "question": "Are you a person with disability (PWD)?", "description": "Persons with disability", "gender": null },
            { "code": "WOMEN", "question": "Do you want to apply under female reservation?", "description": "Female reservation", "gender": "Female" }
        ],
        "courses": {
            "UG": [
                { "id": 54, "name": "BAMS" },
                { "id": 59, "name": "BASLP" },
                { "id": 45, "name": "BDS" },
                { "id": 55, "name": "BHMS" },
                { "id": 60, "name": "BNYS" },
                { "id": 207, "name": "BOTH" },
                { "id": 206, "name": "BPTH" },
                { "id": 57, "name": "BUMS" },
                { "id": 44, "name": "MBBS" }
            ],
            "PG": [
                { "id": 222, "name": "Diploma" },
                { "id": 224, "name": "DNB" },
                { "id": 220, "name": "M.D." },
                { "id": 223, "name": "M.S." },
                { "id": 225, "name": "MD/MS" },
                { "id": 221, "name": "MDS" }
            ]
        }
    }
}
```

---

## 4. What Is Missing / Broken in Backend Response (Action Items for Meeting)

### Issue 1 (High): `Course Category` & `Specialty` Not Showing for PG
- **What happens in the app:** When `Course Level = PG` and `Course = M.D.` or `M.S.`, neither **Course Category** nor **Specialty** appears on the screen.
- **Why:** In `GET /api/student/register/options/?state_id=<id>`, `data.courses.PG` only returns `id` and `name`. It does **not** return `category` or `specialties`.
- **Required Backend Format for `courses.PG`:**
  ```json
  "PG": [
    {
      "id": 220,
      "name": "M.D.",
      "category": "Clinical",
      "specialties": [
        { "id": 671, "specialty_name": "General Medicine" },
        { "id": 622, "specialty_name": "Paediatrics" }
      ]
    },
    {
      "id": 220,
      "name": "M.D.",
      "category": "Non-Clinical",
      "specialties": [
        { "id": 630, "specialty_name": "BIOCHEMISTRY" }
      ]
    }
  ]
  ```
  *(Note: If PG registration is NOT supposed to collect Specialty anymore, backend team must confirm so QA stops expecting Specialty on Sign Up.)*

### Issue 2 (Medium): `MD/MS` (`id: 225`) Still Returned for Maharashtra PG
- **What happens in the app:** Under `State = Maharashtra` (`state_id=1`) and `Course Level = PG`, `Course *` still lists **`MD/MS`** (`id: 225`) alongside `M.D.` and `M.S.`.
- **Action needed:** Remove `MD/MS` from `courses.PG` for Maharashtra if it is not an active PG course there.

### Issue 3 (Medium): Raw Category Codes in Other States (e.g., Uttar Pradesh)
- **What happens in the app:** Selecting **Uttar Pradesh** previously returned raw/unscoped category codes (`AQ`, `BC`, `BS`) in `categories[]`.
- **Action needed:** Verify `GET /api/student/register/options/?state_id=<UP_id>` returns only valid Uttar Pradesh student categories (`OPEN`/`General`, `OBC`, `SC`, `ST`, `EWS`, etc.).

### Issue 4 (Low): `MCC` & `AACCC` in `states[]`
- **Status:** App side already filters out `MCC` and `AACCC` on the Create Account State dropdown (`RegisterController.filterRegistrationStates`), and backend should also keep `states[]` in `/api/student/register/options/` limited to valid registration states.

---

## 5. `POST /api/student/register/` Payload Contract (Verified in App Code)

- **Endpoint:** `POST https://admin.gixa.in/api/student/register/`
- **Core IDs sent:** `state` (`int`), `category` (`int`), `course` (`int`), `specialty` (`int`, sent only when `specialty != null`)
- **Reservations field:**
  - Sent as `"reservations": "DEFENCE,PWD"` (comma-separated `"Yes"` codes) when at least 1 reservation is `"Yes"`.
  - **Omitted completely** from the JSON body when all reservation answers are `"No"`.
- **Verified in `RegisterStudentRequest.toJson()` (`lib/Modules/register/model/register_request.dart`)** and covered by unit tests in `test/register_state_course_scoping_test.dart` (5/5 passing).
