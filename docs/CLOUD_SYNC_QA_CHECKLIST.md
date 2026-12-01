# Cloud Auth & Sync — End-to-End QA Checklist

Branch under test: `feat/supabase-auth-sync`

## 0. Supabase Pre-Check (10s)
- [ ] Run `supabase/migrations/0001_initial_schema.sql` in the Supabase **SQL Editor** (`Success. No rows returned`).
- [ ] Open Supabase **Table Editor → `exercises`** and confirm **201 rows** exist with `user_id = NULL`.
- [ ] *(Optional)* In **Google Cloud Auth Platform → Audience**, click **Publish App** so external Gmail accounts don't hit Google's testing-mode block.

---

## 1. Release Metadata + "Continue Offline" Safety
- [ ] Open the **GitHub Android app → Releases** and confirm the Pre-release title displays `#<build>: <commit title>` instead of only `build-XX`.
- [ ] Install & launch the APK and confirm the **`StrengthMaxxing`** landing screen opens with **Continue with Google** positioned below Email.
- [ ] Tap **`Continue offline →`** and confirm all existing local workouts, PRs, programs, and supplements remain intact.
- [ ] Open **Hub** and confirm the Cloud card shows `Cloud Backup · Not signed in` with a `Sign In` button.

## 2. Google Sign-In & First-Time Local Data Claim
- [ ] In **Hub**, tap **`Sign In`** → **`Continue with Google`** and pick a Google account.
- [ ] Confirm the browser redirects straight back into the app (`com.tarek.workouttracker://login-callback`) and **Hub** shows your email + green **`● Synced`**.
- [ ] Check Supabase **Table Editor** (`workout_sessions`, `workout_sets`, `programs`, `daily_tasks`) and verify historical phone data uploaded under your `user_id` (while the 201 global exercises remain `user_id = NULL`).

## 3. Airplane Mode (Offline Gym Test) → Reconnect Sync
- [ ] Enable **Airplane Mode** on the phone.
- [ ] Log a set / finish a quick workout, toggle a supplement, or log bodyweight — confirm zero UI lag or error dialogs.
- [ ] Open **Hub** (~2–3s later) and confirm status shows amber **`● Offline · Pending sync`**.
- [ ] Disable **Airplane Mode** and tap **`Sync now`** (or background & resume the app) — confirm status returns to green **`● Synced`** and the new rows appear in Supabase.

## 4. Sign-Out Wipe & Full Cloud Restore ("New Phone" Test)
- [ ] Ensure **Hub** shows green **`● Synced`**, then tap **`Sign Out`**.
- [ ] Tap **`Continue offline →`** and confirm **History / Programs** are empty locally while the 201 global exercises remain in the Exercise Library.
- [ ] Open **Hub → Sign In** and sign back into the same Google account — confirm all programs, PRs, workout history, bodyweight logs, and supplements restore automatically.

## 5. Email Account + 6-Digit Password Reset *(Optional)*
- [ ] Test **Create Account** with Email + Password and **Forgot password?**.
- [ ] *(Tip)* Ensure `{{ .Token }}` is included in **Supabase → Authentication → Email Templates** (`Reset Password` & `Confirm signup`) to receive 6-digit in-app codes.

## 6. Regression Sanity Checks
- [ ] **Exercise Swap + RIR/Weights:** Swap an exercise during a workout to a cable handle variation (e.g. `V-Bar Tricep Pushdowns` or `Rope Tricep Pushdowns`) and verify **Target RIR** and **recommended weights** remain visible.
- [ ] **Variation-Aware `Last` Chip:** On the next session (without swapping), tap **`Last`** and confirm both variations appear with the **`LAST`** badge on whichever was performed most recently.
- [ ] **Smartwatch Rest Alert:** Finish a set to start a short rest timer, lock the phone, and confirm the **smartwatch** buzzes with `"Rest complete!"` at `0:00`.
- [ ] **All Lifts Layout:** Open **Progress → All Lifts** and confirm muscle pills align cleanly on the left column and lifts are grouped by primary muscle within each region.
