# Create Account (Sign Up) — Problem Report

**Date:** 28/12/2026  
**Module:** `Create Account` (`RegisterPage` / `RegisterController` / `RegisterMasterApi`)  
**APIs:** `GET /api/student/register/options/?state_id=<id>`, `POST /api/student/register/`

---

## 1. Missing `Course Category` and `Specialty` Fields for `PG` Courses

### Problem
When the user selects **Course Level: `PG`** and **Course: `M.S.`** (or `M.D.`), the **Course Category** (`Clinical` / `Non-Clinical` / `Para-Clinical`) and **Specialty** dropdowns do **not** appear.

### Root Cause (Backend Response)
`GET /api/student/register/options/?state_id=<id>` currently returns `courses.PG` with only `id` and `name`:

```json
"courses": {
  "UG": [{ "id": 44, "name": "MBBS" }],
  "PG": [{ "id": 220, "name": "M.D." }, { "id": 223, "name": "M.S." }]
}
```

Because `category` and `specialties` are missing from `courses.PG`, the app parses `category = null` and `specialties = []`, so both dependent dropdowns remain hidden.

### Backend Requirement
Include `category` and `specialties` inside each `courses.PG` item for the selected state:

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

*(The app already parses `category` and `specialties` in `CourseModel.fromJson` once returned by the API.)*

---

## 2. Crash on Tapping `Complete Registration` (`_focusToField`)

### Error Log
```text
Unhandled Exception: Null check operator used on a null value
#0      RegisterPage._focusToField (package:Gixa/Modules/register/view/register_page.dart:44:24)
#1      RegisterPage._submit (package:Gixa/Modules/register/view/register_page.dart:847:9)
```

### Root Cause (App Side)
In `lib/Modules/register/view/register_page.dart` (`_focusToField`):

```dart
Scrollable.ensureVisible(
  focusNode.context!,
  ...
);
```

When the user is scrolled down to the bottom of the form and taps **Complete Registration**, if an earlier required field (e.g. `First Name`, `Last Name`, or `Email`) is empty and scrolled off-screen, `focusNode.context` is `null`. Calling `focusNode.context!` throws a `Null check operator used on a null value` crash.
