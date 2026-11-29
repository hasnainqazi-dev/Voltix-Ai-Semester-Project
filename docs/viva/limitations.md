# WattWise - Limitations

What the project does not do, or does only partly, and why. Numbers are from `results_summary.md`.

## Data

1. **The models are trained on UK homes, not Pakistani homes.** London Smart Meters was the only large, clean, public dataset with daily and half-hourly readings for hundreds of households. UK homes use electricity differently (electric heating in winter, little air-conditioning), so patterns learned there do not fully transfer.
2. **The Pakistan test is small.** Only 41 PRECON houses (Lahore), mostly from June 2018 to June 2019. It is a first check, not proof.
3. **London data is from 2012-2014** and only Std-tariff households with at least 99% valid days were kept (300 of 2,329 candidates), so homes with patchy meters are not represented.
4. **No Pakistani holiday list** was available, so `is_holiday` is 0 for every Pakistani day.
5. **770 London days (0.44%) were filled by interpolation**; they are flagged (`was_filled`) but still used.

## Models

6. **The forecast beats "same as yesterday" only modestly** in London (MAE 1.998 vs 2.290) and **not at all on MAE in Pakistan** (3.474 vs 3.439).
7. **The simple rule beats two of the models:** month-end projection MAE 22.58 (model) vs 21.57 (average so far x days in month), with the right slab in 80.8% (model) vs 82.2% (rule) of months, and slab accuracy 0.831 (SVM) vs 0.843 (slab of the simple projection). The model projection is kept only for its lower RMSE (fewer very large errors), and the classifier is only a "second opinion" in the app.
8. **Per-house retraining failed in Pakistan** (0 of 41 houses beat the baseline): 60 summer days are not enough to learn a house's whole year.
9. **Linear Regression cannot capture seasons by itself.** It only sees the last 7 days; temperature and month were tested and did not help, so they were left out.
10. **One fixed unusual-day threshold (8.87 kWh)** is easier for heavy users to cross than for light users; a per-household threshold would be fairer.
11. **The slab classifier was trained on cut-off days 10, 15 and 20.** On other days its answer is less reliable (the API says so in a note).
12. **Clustering needs a 48-slot half-hourly profile.** Users who only enter daily readings get no group (the app explains why). k = 3 was chosen for clear names although k = 2 and k = 4 have slightly higher silhouette scores.
13. **Uncertainty is not shown.** Forecasts and bills are single numbers without a range.

## Billing

14. **Tariff rates are placeholders.** All rupee amounts use example rates in `course_project/tariffs/pk_tariff.csv`; the real rates must be added by the project owner.
15. **The billing is simplified:** charges are telescopic (each slab's units at that slab's rate) with one fixed charge and one tax percentage. Real Pakistani bills also have protected/unprotected categories, fuel price adjustments, several taxes and time-of-use rates, which are not modelled.
16. **Appliance costs are estimates:** monthly units = watts x hours x 30 / 1000 from what the user enters, and each appliance gets its share of the whole slab bill.

## Application

17. **The API is a development server** (`flask run`) with no login, no HTTPS and one local SQLite file. It is meant for a demo on one computer or a local Wi-Fi, not for real users on the internet.
18. **Readings are daily kWh values typed in by the user**, not cumulative meter readings, and there is no edit history or delete endpoint (a new reading for the same day replaces the old one).
19. **The forecast needs every day of the current month and the 7 days before the cut-off.** If a day is missing the API returns a clear error instead of a guess; with fewer than 7 days it uses the simple rule.
20. **The Android app builds (`flutter build apk --debug` succeeds) but was not run on a device or emulator in this project's checks**; web was tested in Chrome against the live API. The Flutter test runner on Windows sometimes crashes (`flutter_tester` exit code -1073741819), which is a tool problem, not a failing test.
