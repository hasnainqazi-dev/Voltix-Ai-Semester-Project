# Voltix - Likely viva questions and short answers

Numbers are from `results_summary.md`.

## Data

**1. What data did you use and why?**
The London Smart Meters dataset: daily kWh (`daily_dataset.csv`), half-hourly profiles (`hhblock_dataset`), household information and UK bank holidays. It is large, public, clean and has both daily and half-hourly data, which no Pakistani dataset of that size offers.

**2. Why UK data for a Pakistani bill app?**
There is no large open Pakistani smart-meter dataset with hundreds of homes over more than a year. The forecasting idea (tomorrow looks like recent days) is general, so we trained on London and then tested on 41 Pakistani homes (PRECON) without retraining, to check how well it transfers.

**3. How did you choose the 300 households?**
From 1 Jul 2012 to 31 Jan 2014 (580 days), Std-tariff households only. A day is valid when it has all 48 half-hour readings and more than 0 kWh. 2,329 households had at least 99% valid days; 300 were sampled with `random_state=42`.

**4. How did you handle missing or bad days?**
The few invalid days (770, 0.44%) were filled by interpolation within each household and flagged with `was_filled`. We also found and fixed swapped day/month dates in the holiday file, checked by weekday.

**5. Why only 300 households?**
Enough for stable models (174,000 daily rows) while keeping notebooks fast to run and explain. The selection is random, so it is not cherry-picked.

## Features and leakage

**6. What features does the forecast use?**
Yesterday's kWh (`lag_1`), the same weekday last week (`lag_7`), the average of the last 7 days (`rolling_mean_7`), the day of week (one-hot, Monday as reference) and a holiday flag.

**7. How did you avoid data leakage?**
All lag features use only past days (`groupby` + `shift`), so today's value never enters its own features; we recomputed them independently and they match exactly. The split is by time (test starts 1 Oct 2013), the scaler is fitted inside a pipeline on training folds only, and the classifier is split by household so the same home is never in train and test.

**8. Why no temperature or weather features?**
We tested them: adding temperature and month changed MAE by +0.0037 kWh/day, slightly worse. The lags already carry the season (a cold week shows up in recent usage), and an app would need a weather service at prediction time. So weather stays an experiment, not part of the deployed model.

**9. Why one-hot encode the day of week?**
Days are categories, not numbers: Sunday is not "seven times" Monday. One-hot with Monday as the reference avoids a fake order and the dummy-variable trap.

## Models

**10. Why Linear Regression for the forecast?**
It is simple, fast, explainable (each coefficient has a meaning) and from the course. With lag features it already beats the baseline by 12.8% MAE in London.

**11. What is the baseline and why compare with it?**
"Same as yesterday". A model is only useful if it beats the simplest guess; comparing with it shows the real value the model adds.

**12. How is the month-end total forecast?**
Units used so far this month, plus a day-by-day forecast for the remaining days, where each forecast is fed back as "yesterday" for the next day. The same method gives the 7-day forecast.

**12a. Why use the model projection and not the simple rule "average so far x days in month"?**
On 1,200 test household-months (cut-off day 15) the model has a much lower RMSE (47.2 vs 69.0 units) and a higher R2 (0.97 vs 0.93), so it makes fewer very large errors, which matter most for the rupee estimate. But the simple rule is slightly better on MAE (21.57 vs 22.58) and on slab accuracy (right slab 82.2% vs 80.8%). So we keep the model for the month-end and rupee estimate, and report the simple rule honestly as a strong baseline for slab warnings. This comparison used the test months, so it is not a fully held-out result.

**13. How does the slab warning work?**
The main slab is the slab of the forecast month-end total, with units left before the next slab, its rate and the projected bill. A slab classifier (SVM) gives a second opinion from units so far, days elapsed and the simple projection.

**14. Which classifiers did you compare and why SVM?**
Logistic Regression, KNN, Decision Tree and SVM with 5-fold cross-validation grouped by household (CV accuracy 0.817, 0.830, 0.823, 0.819). SVM was chosen for the best macro recall, which matters because the expensive high slabs are rare.

**15. Does the classifier beat a simple rule?**
No. The rule "slab of the simple projection" gets 0.843 accuracy vs 0.831 for the SVM, so the classifier is shown only as a second opinion. The app's main slab comes from the forecast, but in notebook 03 that was not better than the simple rule either (right slab 80.8% vs 82.2%). Reporting this honestly is part of the evaluation.

**16. How did you choose k for K-Means?**
With the elbow plot and silhouette scores for k = 2 to 8 on scaled 48-slot profiles. k = 3 (silhouette 0.416) gives clear low / medium / high groups; k = 2 (0.455) and k = 4 (0.445) score slightly higher, but k = 2 is too coarse and k = 4 only splits off 8 night-heating homes.

**17. Why scale before K-Means?**
K-Means uses distances, so slots with large values would dominate. StandardScaler puts every half-hour slot on the same scale.

**18. How are unusual days detected?**
A day is unusual when it is more than the training residual mean + 3 standard deviations (8.87 kWh) above the forecast. 701 test days were flagged; the clearest case was one home using 94-322 kWh/day for ten days.

## Evaluation

**19. How did you split the data?**
Forecast: by time (train to 30 Sep 2013, test from 1 Oct 2013), because the future must not be used to predict the past. Classifier: by household with GroupShuffleSplit (240 train, 60 test homes) and GroupKFold for cross-validation.

**20. Is there overfitting?**
Not much: forecast train R2 0.847 vs test 0.833. The classifier is tested on 60 households it never saw, and cross-validation scores are close to the test score.

**21. Which metrics did you use and why?**
MAE (average error in kWh, easy to explain), RMSE (punishes big misses) and R2 for the forecast; accuracy, macro precision, macro recall and "within one slab" for the classifier; silhouette for clustering. We also turned the forecast error into rupees: at day 15 the bill error is Rs 528 on average (9.7%).

**22. What did the residual plots show?**
Residuals are centred on zero (training mean 0.000, std 2.957), and the errors get bigger for households with bigger usage (the cloud widens to the right): a home using 40 kWh a day varies more in absolute kWh than one using 3. A few extreme days (one home used 94-322 kWh/day for ten days in December 2013) also make RMSE much larger than MAE. The unusual-day rule is built from these training residuals.

**23. How well does it work in Pakistan?**
On 41 PRECON homes the London model reaches MAE 3.474 vs 3.439 for the baseline: it does not beat the baseline on MAE, but the error relative to average use (17.0%) is similar to London (18.9%), and R2 is 0.889. It is better than the baseline in 24 of 41 houses.

**24. Did retraining on each Pakistani house help?**
No. Refitting on each house's first 60 days beat the baseline in 0 of 41 houses (MAE 9.04 vs 2.91). Those 60 days are all summer, so the models over-predicted autumn and winter by about 5 kWh/day. The London model, trained on all seasons, transfers better.

## Billing

**25. Why the Pakistani tariff?**
The app is for Pakistani households, so bills must follow the Pakistani slab system: each slab's units at that slab's rate, plus a fixed charge and tax. The tariff is a CSV file, so it can be updated without changing code.

**26. Are the rates real?**
Not yet: the rates in `pk_tariff.csv` are placeholders, and the README and the app's Settings say so. The billing logic is tested by hand-checked cases (for example 250 units across two slabs). Changing the rates needs no retraining.

## API and app

**27. How is the system built?**
Three layers: `core/` (Python, OOP: Tariff, BillCalculator, the Voltix service), a thin Flask REST API that stores data in SQLite and calls `core`, and a TypeScript web app (React) that only talks to the API. All calculations happen in `core`, so the notebooks, API and app use the same code.

**28. How does the API handle bad input?**
Every check lives in `core` and raises `InputError`, which the API returns as HTTP 400 with a readable message (negative kWh, future dates, repeated dates, missing days, wrong profile length). Unknown households give 404 and unexpected errors a safe 500 without internal details.

**29. What happens with very little or patchy data?**
With fewer than 7 days of history the forecast uses the simple projection and says so. If a needed day is missing, the API refuses with the exact missing dates instead of returning a wrong number.

**30. How did you test the system?**
60 Python unit tests (billing, service, appliances, tips, API), a smoke test that starts the real API and calls every endpoint on the demo household, web app tests for the API client and the input parsing, a strict TypeScript type check, and a browser check of every screen against the live API (light and dark mode, desktop and phone width).
