# Hannah Dong | DH 5160 | Week 12 Primer Activity
# Outcome customized to PAQ670 moderate recreational activity days per week.
# In RStudio: open this file, choose a working folder, then click Source.
# The script downloads official data and saves tables, figures, and a text log.
# Aligned with the supplied DH5160_Week12_Primer_Poisson.R tutorial.
# One permitted strategy (median) is selected; optional kNN/MICE demonstrations
# and MICE-only convergence plots are not needed for this chosen strategy.

derive_days <- function(parent, raw_days) {
  result <- rep(NA_real_, length(parent))
  result[which(parent == 2)] <- 0
  valid <- which(parent == 1 & raw_days %in% 1:7)
  result[valid] <- raw_days[valid]
  result
}

weighted_median <- function(x, weights) {
  ok <- is.finite(x) & is.finite(weights) & weights > 0
  if (!any(ok)) stop("No observed donors with positive weights.")
  x <- x[ok]
  weights <- weights[ok]
  order_x <- order(x)
  x <- x[order_x]
  cumulative <- cumsum(weights[order_x]) / sum(weights)
  x[which(cumulative >= .5)[1]]
}

fill_median <- function(x, weights, eligible) {
  eligible <- !is.na(eligible) & eligible
  donors <- eligible & !is.na(x)
  value <- weighted_median(x[donors], weights[donors])
  imputed <- eligible & is.na(x)
  x[imputed] <- value
  list(values = x, imputed = imputed, median = value)
}

should_fit_nb <- function(dispersion) {
  # 1.5 is a course diagnostic rule of thumb, not a formal survey-adjusted test.
  is.finite(dispersion) && dispersion > 1.5
}

missing_patterns <- function(x) {
  stopifnot(is.data.frame(x), nrow(x) > 0, ncol(x) > 0)
  flags <- is.na(x)
  keys <- apply(flags, 1, paste, collapse = "|")
  unique_keys <- unique(keys)
  patterns <- as.data.frame(flags[match(unique_keys, keys), , drop = FALSE])
  names(patterns) <- paste0(names(x), "_missing")
  patterns$N <- tabulate(match(keys, unique_keys), nbins = length(unique_keys))
  patterns$Percentage <- 100 * patterns$N / nrow(x)
  patterns[order(-patterns$N), , drop = FALSE]
}

ratio_table <- function(model, label) {
  b <- coef(model)
  se <- sqrt(diag(vcov(model)))
  critical <- if (inherits(model, "svyglm")) {
    qt(.975, df = model$df.residual)
  } else {
    qnorm(.975)
  }
  result <- data.frame(Model = label, Term = names(b),
    Ratio = exp(b), Lower95 = exp(b - critical * se),
    Upper95 = exp(b + critical * se), row.names = NULL)
  result[result$Term != "(Intercept)", ]
}

load_xpt <- function(name, data_dir) {
  path <- file.path(data_dir, paste0(name, ".XPT"))
  if (!file.exists(path)) {
    url <- paste0("https://wwwn.cdc.gov/Nchs/Data/Nhanes/Public/2017/DataFiles/",
                  name, ".XPT")
    download.file(url, path, mode = "wb", quiet = TRUE)
  }
  as.data.frame(haven::read_xpt(path))
}

needed <- c("haven", "survey", "MASS")
missing_packages <- needed[!vapply(needed, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing_packages)) {
  install.packages(missing_packages, repos = "https://cloud.r-project.org")
}
suppressPackageStartupMessages(library(survey))

output_dir <- "Hannah_Dong_Week12_outputs"
data_dir <- Sys.getenv("NHANES_DATA_DIR", unset = file.path(output_dir, "data"))
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(data_dir, recursive = TRUE, showWarnings = FALSE)
log_file <- file.path(output_dir, "Week12_results.txt")
sink(log_file, split = TRUE)
options(width = 110)
cat("WEEK 12: MISSINGNESS, IMPUTATION, AND COUNT OUTCOMES IN R\n")
cat("Execution:", R.version.string, "\n\n")

# CUSTOMIZATION 1: Keep all examined participants for the survey design first.
# Adult-domain filtering occurs after svydesign(), preserving design information.
demo <- load_xpt("DEMO_J", data_dir)
paq <- load_xpt("PAQ_J", data_dir)
bmx <- load_xpt("BMX_J", data_dir)
stopifnot(!anyDuplicated(demo$SEQN), !anyDuplicated(paq$SEQN), !anyDuplicated(bmx$SEQN))
demo <- demo[c("SEQN", "RIDSTATR", "RIDAGEYR", "RIAGENDR", "WTMEC2YR", "SDMVSTRA", "SDMVPSU")]
paq <- paq[c("SEQN", "PAQ665", "PAQ670")]
bmx <- bmx[c("SEQN", "BMXBMI")]
merged <- merge(merge(demo, paq, by = "SEQN", all.x = TRUE), bmx,
                by = "SEQN", all.x = TRUE)
mec <- merged[which(merged$RIDSTATR == 2 & merged$WTMEC2YR > 0 &
                    !is.na(merged$SDMVSTRA) & !is.na(merged$SDMVPSU)), ]
mec$Age <- as.numeric(mec$RIDAGEYR)
mec$Sex <- factor(mec$RIAGENDR, levels = c(1, 2), labels = c("Male", "Female"))
mec$BMI_original <- as.numeric(mec$BMXBMI)
mec$BMI_original[!is.na(mec$BMI_original) & mec$BMI_original <= 0] <- NA_real_
adult <- !is.na(mec$Age) & mec$Age >= 20 & !is.na(mec$Sex)

# CUSTOMIZATION 2: Derive zero only from a confirmed PAQ665 = 2 (No).
# A skipped day question is not an unknown outcome. Codes 77/99 are not counts.
# PAQ670 (not PAD670) is the official day-count variable; PAD675 measures minutes.
contradiction <- adult & mec$PAQ665 == 2 & !is.na(mec$PAQ670)
if (any(contradiction, na.rm = TRUE)) stop("Inconsistent participation and day responses require review.")
mec$Days_original <- derive_days(mec$PAQ665, mec$PAQ670)
genuine_day_gap <- adult & mec$PAQ665 == 1 & is.na(mec$Days_original)
raw_blank <- sum(is.na(mec$PAQ670[adult]))
derived_zero <- sum(mec$Days_original[adult] == 0, na.rm = TRUE)

# CUSTOMIZATION 3: Single weighted median imputation, not multiple imputation.
# Day donors must report participation and valid 1-7 days. Unknown parents remain NA.
# BMI donors are observed adults. Design variables and weights are never imputed.
days_fill <- fill_median(mec$Days_original, mec$WTMEC2YR, adult & mec$PAQ665 == 1)
bmi_fill <- fill_median(mec$BMI_original, mec$WTMEC2YR, adult)
mec$Days <- days_fill$values
mec$BMI <- bmi_fill$values
mec$Days_imputed <- days_fill$imputed
mec$BMI_imputed <- bmi_fill$imputed
mec$Age10 <- mec$Age / 10
mec$BMI5 <- mec$BMI / 5
mec$analysis_eligible <- adult & !is.na(mec$Days) & !is.na(mec$BMI)
mec$complete_case <- mec$analysis_eligible & !mec$Days_imputed & !mec$BMI_imputed
clean <- mec[mec$analysis_eligible, ]
stopifnot(all(clean$Days %in% 0:7), all(clean$BMI > 0))
stopifnot(all(mec$Days[which(adult & mec$PAQ665 == 2)] == 0))
stopifnot(all(mec$Days_original[adult & !mec$Days_imputed] ==
              mec$Days[adult & !mec$Days_imputed], na.rm = TRUE))

missingness <- data.frame(Variable = c("Derived activity days", "BMI"),
  Before = c(sum(is.na(mec$Days_original[adult])), sum(is.na(mec$BMI_original[adult]))),
  Imputed = c(sum(mec$Days_imputed[adult]), sum(mec$BMI_imputed[adult])),
  After = c(sum(is.na(mec$Days[adult])), sum(is.na(mec$BMI[adult]))))
flow <- data.frame(Stage = c("Demographic records", "Full examined survey design", "Adults age 20+",
                             "Cleaned model sample", "Complete-case sensitivity sample"),
                   N = c(nrow(demo), nrow(mec), sum(adult), nrow(clean), sum(mec$complete_case)))
cat("SAMPLE FLOW\n"); print(flow, row.names = FALSE)
cat("\nRaw blank PAQ670:", raw_blank, "\nDerived zero days from confirmed No:", derived_zero,
    "\nGenuine missing days after skip handling:", sum(genuine_day_gap, na.rm = TRUE), "\n")
cat("Weighted median imputation values: days =", days_fill$median, "; BMI =", bmi_fill$median, "\n")
cat("\nMISSING VALUES BEFORE AND AFTER IMPUTATION\n"); print(missingness, row.names = FALSE)
write.csv(flow, file.path(output_dir, "sample_flow.csv"), row.names = FALSE)
write.csv(missingness, file.path(output_dir, "missingness.csv"), row.names = FALSE)
write.csv(clean, file.path(output_dir, "cleaned_adult_data.csv"), row.names = FALSE)

# TUTORIAL ALIGNMENT: Joint patterns and per-variable missingness after skip handling.
# These base-R equivalents do not require naniar/VIM solely to create diagnostics.
before <- data.frame(Age = mec$Age[adult], Sex = mec$Sex[adult],
                     Days = mec$Days_original[adult], BMI = mec$BMI_original[adult])
patterns <- missing_patterns(before)
variable_missing <- data.frame(Variable = names(before),
  Missing = colSums(is.na(before)),
  Percent = 100 * colMeans(is.na(before)), row.names = NULL)
cat("\nJOINT MISSINGNESS PATTERNS (TRUE = unknown, after skip logic)\n")
print(patterns, row.names = FALSE)
cat("\nPER-VARIABLE MISSINGNESS PERCENTAGES\n"); print(variable_missing, row.names = FALSE)
write.csv(patterns, file.path(output_dir, "missingness_patterns.csv"), row.names = FALSE)
write.csv(variable_missing, file.path(output_dir, "missingness_percentages.csv"), row.names = FALSE)
stopifnot(sum(patterns$N) == sum(adult))

# CUSTOMIZATION 4: Use full official survey weights, strata, and PSUs, not age-based custom weights.
design_all <- svydesign(ids = ~SDMVPSU, strata = ~SDMVSTRA, weights = ~WTMEC2YR,
                        nest = TRUE, data = mec)
design_adult <- subset(design_all, analysis_eligible)
design_complete <- subset(design_all, complete_case)
weighted_mean <- svymean(~Days, design_adult)
weighted_variance <- svyvar(~Days, design_adult)
cat("\nSURVEY-WEIGHTED MEAN AND VARIANCE OF DAYS\n")
print(weighted_mean); print(weighted_variance)
cat("Design strata:", length(unique(mec$SDMVSTRA)), "; design degrees of freedom:", degf(design_adult), "\n")

# CUSTOMIZATION 5: Count outcome and interpretable predictor units.
# Ratios compare 10 more years, Female versus Male, and 5 higher BMI units.
model_formula <- Days ~ Age10 + Sex + BMI5
poisson_fit <- glm(model_formula, family = poisson(link = "log"), data = clean)
poisson_phi <- sum(residuals(poisson_fit, type = "pearson")^2) / df.residual(poisson_fit)
cat("\nORDINARY POISSON MODEL (not survey-adjusted inference)\n")
print(summary(poisson_fit))
cat("Pearson residual dispersion:", poisson_phi, "\n")
cat("This conditional diagnostic is not a survey-adjusted significance test.\n")

# TUTORIAL ALIGNMENT: Keep the age-based toy weighting example separate from inference.
# These arbitrary weights are NOT NHANES weights and never enter the primary results.
clean$educational_weight <- ifelse(clean$Age >= 65, 1.5, 1)
educational_fit <- glm(model_formula, family = poisson(link = "log"), data = clean,
                       weights = educational_weight)
cat("\nEDUCATIONAL CUSTOM-WEIGHT EXAMPLE ONLY (not representative population inference)\n")
print(summary(educational_fit)); print(exp(coef(educational_fit)))
write.csv(data.frame(Term = names(coef(educational_fit)),
                    Expected_count_ratio = exp(coef(educational_fit)), row.names = NULL),
          file.path(output_dir, "educational_custom_weights.csv"), row.names = FALSE)

nb_fit <- NULL
if (should_fit_nb(poisson_phi)) {
  nb_fit <- MASS::glm.nb(model_formula, data = clean, control = glm.control(maxit = 100))
  cat("\nORDINARY NEGATIVE BINOMIAL COMPARISON\n"); print(summary(nb_fit))
} else {
  cat("\nNo clear ordinary Poisson overdispersion by the 1.5 course heuristic; NB not fitted.\n")
}

# Quasi-Poisson keeps the log-mean relationship while using design-based standard errors.
# The survey package gives the same point estimates/SEs as its Poisson fit and avoids
# non-integer-weight warnings. Ordinary quasi-family AIC is not defined.
survey_fit <- svyglm(model_formula, design = design_adult, family = quasipoisson(link = "log"))
# The original tutorial also fits a survey Poisson family. Its mean estimates and
# design-based standard errors equal the quasi-family fit; it is not a second NB model.
survey_poisson_fit <- svyglm(model_formula, design = design_adult, family = poisson(link = "log"))
cat("\nSURVEY POISSON FAMILY COMPARISON\n"); print(summary(survey_poisson_fit))
family_check <- data.frame(Term = names(coef(survey_fit)),
  Poisson_estimate = coef(survey_poisson_fit), Quasi_estimate = coef(survey_fit),
  Poisson_SE = sqrt(diag(vcov(survey_poisson_fit))),
  Quasi_SE = sqrt(diag(vcov(survey_fit))), row.names = NULL)
stopifnot(isTRUE(all.equal(coef(survey_poisson_fit), coef(survey_fit), tolerance = 1e-8)),
          isTRUE(all.equal(vcov(survey_poisson_fit), vcov(survey_fit), tolerance = 1e-8)))
write.csv(family_check, file.path(output_dir, "survey_family_comparison.csv"), row.names = FALSE)
complete_fit <- svyglm(model_formula, design = design_complete, family = quasipoisson(link = "log"))
cat("\nFULL SURVEY-WEIGHTED QUASI-POISSON MEAN MODEL\n"); print(summary(survey_fit))
ratios <- rbind(ratio_table(poisson_fit, "Ordinary Poisson"),
                ratio_table(survey_fit, "Survey quasi-Poisson"))
if (!is.null(nb_fit)) ratios <- rbind(ratios, ratio_table(nb_fit, "Ordinary negative binomial"))
cat("\nEXPECTED-COUNT RATIOS AND 95% INTERVALS\n"); print(ratios, row.names = FALSE)
write.csv(ratios, file.path(output_dir, "count_ratios.csv"), row.names = FALSE)

models <- data.frame(Model = "Ordinary Poisson", N = nrow(clean), AIC = AIC(poisson_fit),
                     Pearson_dispersion = poisson_phi)
if (!is.null(nb_fit)) {
  models <- rbind(models, data.frame(Model = "Ordinary negative binomial", N = nrow(clean),
    AIC = AIC(nb_fit), Pearson_dispersion = sum(residuals(nb_fit, type = "pearson")^2) / df.residual(nb_fit)))
}
models <- rbind(models, data.frame(Model = "Survey quasi-Poisson", N = nrow(clean),
                                  AIC = NA_real_, Pearson_dispersion = NA_real_))
cat("\nMODEL COMPARISON: AIC compares only the ordinary models on identical rows\n")
print(models, row.names = FALSE)
write.csv(models, file.path(output_dir, "model_comparison.csv"), row.names = FALSE)

sensitivity <- data.frame(Term = names(coef(survey_fit))[-1],
  Imputed_ratio = exp(coef(survey_fit)[-1]),
  Complete_case_ratio = exp(coef(complete_fit)[-1]), row.names = NULL)
sensitivity$Relative_difference_percent <- 100 *
  (sensitivity$Imputed_ratio / sensitivity$Complete_case_ratio - 1)
cat("\nCOMPLETE-CASE SENSITIVITY\n"); print(sensitivity, row.names = FALSE)
write.csv(sensitivity, file.path(output_dir, "complete_case_sensitivity.csv"), row.names = FALSE)

# All observations describe one typical week, so no exposure-time offset is needed.
# Neither Poisson nor NB enforces the seven-day ceiling; report their implied tails.
w <- clean$WTMEC2YR / sum(clean$WTMEC2YR)
observed <- vapply(0:7, function(k) sum(w * (clean$Days == k)), numeric(1))
mu_p <- fitted(poisson_fit)
fit_prob <- data.frame(Days = 0:7, Observed_weighted = observed,
  Ordinary_Poisson = vapply(0:7, function(k) mean(dpois(k, mu_p)), numeric(1)))
if (!is.null(nb_fit)) {
  mu_nb <- fitted(nb_fit)
  fit_prob$Ordinary_NB <- vapply(0:7, function(k) mean(dnbinom(k, mu = mu_nb, size = nb_fit$theta)), numeric(1))
}
mu_s <- as.numeric(predict(survey_fit, type = "response"))
fit_prob$Survey_Poisson_working <- vapply(0:7, function(k) sum(w * dpois(k, mu_s)), numeric(1))
tail_prob <- c(Ordinary_Poisson = mean(ppois(7, mu_p, lower.tail = FALSE)),
  Survey_Poisson_working = sum(w * ppois(7, mu_s, lower.tail = FALSE)))
if (!is.null(nb_fit)) tail_prob <- c(tail_prob,
  Ordinary_NB = mean(pnbinom(7, mu = mu_nb, size = nb_fit$theta, lower.tail = FALSE)))
cat("\nIMPLIED PROBABILITY ABOVE THE OBSERVED 0-7 SUPPORT\n"); print(tail_prob)
cat("Quasi-Poisson itself does not define a full probability distribution.\n")
cat("The survey Poisson tail above is a diagnostic working-distribution calculation, not a quasi-model probability.\n")
write.csv(fit_prob, file.path(output_dir, "count_distribution.csv"), row.names = FALSE)

png(file.path(output_dir, "missingness.png"), width = 1600, height = 850, res = 180)
par(mar = c(4.4, 4.4, 3, 1))
positions <- barplot(rbind(missingness$Before, missingness$After), beside = TRUE,
  names.arg = c("Activity days", "BMI"), col = c("#456D90", "#3A927D"),
  ylim = c(0, max(missingness$Before) * 1.25), ylab = "Number of genuine missing values",
  main = "Missing values before and after median imputation", border = NA)
legend("topright", c("Before", "After"), fill = c("#456D90", "#3A927D"), bty = "n")
text(positions, as.matrix(rbind(missingness$Before, missingness$After)) + 2,
     labels = as.vector(rbind(missingness$Before, missingness$After)), cex = .9)
dev.off()

png(file.path(output_dir, "missingness_patterns.png"), width = 1600, height = 850, res = 180)
par(mfrow = c(1, 2), mar = c(4.5, 4.5, 3, 1))
flag_columns <- paste0(names(before), "_missing")
nr <- nrow(patterns)
image(1:4, seq_len(nr), t(as.matrix(patterns[nr:1, flag_columns])),
      col = c("#D7E6E2", "#C55A4A"), zlim = c(0, 1), axes = FALSE,
      xlab = "", ylab = "Missingness pattern", main = "Joint missingness patterns")
axis(1, at = 1:4, labels = names(before))
axis(2, at = seq_len(nr), labels = paste0("n = ", patterns$N[nr:1]), las = 1, cex.axis = .8)
box()
mtext("Pale green = observed/derived; orange = unknown", side = 3, line = .25, cex = .65)
bp <- barplot(variable_missing$Percent, names.arg = variable_missing$Variable,
  col = "#456D90", border = NA, ylim = c(0, max(variable_missing$Percent) * 1.25),
  ylab = "Missing percentage", main = "Unknown values by variable")
text(bp, variable_missing$Percent + .08, labels = sprintf("%.2f%%", variable_missing$Percent), cex = .8)
dev.off()

# TUTORIAL ALIGNMENT: Compare observed and completed BMI distributions for median imputation.
# The 90 fills are identical; a density plot of those fills alone would not be informative.
bmi_observed <- mec$BMI_original[adult & !is.na(mec$BMI_original)]
bmi_breaks <- seq(floor(min(clean$BMI) / 5) * 5, ceiling(max(clean$BMI) / 5) * 5, by = 5)
bmi_ymax <- 1.12 * max(hist(bmi_observed, breaks = bmi_breaks, plot = FALSE)$counts,
                       hist(clean$BMI, breaks = bmi_breaks, plot = FALSE)$counts)
png(file.path(output_dir, "bmi_imputation_comparison.png"), width = 1600, height = 850, res = 180)
par(mfrow = c(1, 2), mar = c(4.4, 4.4, 3, 1))
hist(bmi_observed, breaks = bmi_breaks, col = "#456D90", border = "white", ylim = c(0, bmi_ymax),
     xlab = "BMI (kg/m2)", main = paste0("Observed BMI (n = ", length(bmi_observed), ")"))
abline(v = bmi_fill$median, col = "#8E4A3C", lty = 2, lwd = 2)
hist(clean$BMI, breaks = bmi_breaks, col = "#3A927D", border = "white", ylim = c(0, bmi_ymax),
     xlab = "BMI (kg/m2)", main = paste0("Completed BMI (n = ", nrow(clean), ")"))
abline(v = bmi_fill$median, col = "#8E4A3C", lty = 2, lwd = 2)
legend("topright", legend = paste(sum(clean$BMI_imputed), "values filled at", bmi_fill$median),
       bty = "n", cex = .75)
dev.off()

# TUTORIAL ALIGNMENT: These are in-sample diagnostics, not held-out predictive validation.
response_residual <- residuals(poisson_fit, type = "response")
training_rows <- data.frame(SEQN = clean$SEQN, Observed_days = clean$Days,
  Ordinary_fitted = as.numeric(mu_p), Ordinary_response_residual = as.numeric(response_residual),
  Survey_fitted = mu_s)
write.csv(training_rows, file.path(output_dir, "in_sample_predictions.csv"), row.names = FALSE)
# Smooth eight observed-count group means to avoid singular LOESS fits at repeated integers.
survey_groups <- aggregate(mu_s, list(Observed_days = clean$Days), mean)
names(survey_groups)[2] <- "Mean_fitted"
survey_groups$N <- as.numeric(table(factor(clean$Days, levels = survey_groups$Observed_days)))
smooth_fit <- loess(Mean_fitted ~ Observed_days, data = survey_groups, weights = N,
                    span = 1, degree = 1, control = loess.control(surface = "direct"))
smooth_x <- seq(min(clean$Days), max(clean$Days), length.out = 100)
png(file.path(output_dir, "tutorial_training_diagnostics.png"), width = 1600, height = 1200, res = 180)
par(mfrow = c(2, 2), mar = c(4.3, 4.4, 3, 1))
plot(clean$Days, mu_p, pch = 16, cex = .35, col = adjustcolor("#456D90", .2),
     xlab = "Observed days", ylab = "Fitted mean days", xlim = c(0, 7), ylim = c(0, 7),
     main = "Ordinary Poisson observed and fitted")
abline(0, 1, lty = 2, col = "#8E4A3C")
hist(response_residual, breaks = 30, col = "#456D90", border = "white",
     xlab = "Observed minus fitted days", main = "Response residual histogram")
plot(mu_p, response_residual, pch = 16, cex = .35, col = adjustcolor("#456D90", .2),
     xlab = "Fitted mean days", ylab = "Response residual", main = "Response residuals and fitted means")
abline(h = 0, lty = 2, col = "#8E4A3C")
plot(clean$Days, mu_s, pch = 16, cex = .35, col = adjustcolor("#287F73", .2),
     xlab = "Observed days", ylab = "Survey-fitted mean days", xlim = c(0, 7), ylim = c(0, 7),
     main = "Survey model observed and fitted")
abline(0, 1, lty = 2, col = "#8E4A3C")
lines(smooth_x, predict(smooth_fit, newdata = data.frame(Observed_days = smooth_x)),
      col = "#223B62", lwd = 2)
legend("topleft", c("Equality reference", "LOESS of group mean fitted counts"),
       lty = c(2, 1), col = c("#8E4A3C", "#223B62"), bty = "n", cex = .65)
dev.off()

png(file.path(output_dir, "count_distribution.png"), width = 1600, height = 850, res = 180)
par(mar = c(4.4, 4.4, 3, 1))
barplot(100 * observed, names.arg = 0:7, col = "#3A927D", border = NA,
        xlab = "Moderate recreational activity days per typical week", ylab = "Survey-weighted percentage",
        main = "Moderate recreational activity among adults age 20 and older")
dev.off()

png(file.path(output_dir, "count_ratios.png"), width = 1600, height = 850, res = 180)
par(mar = c(4.4, 9, 3, 1))
rt <- ratios[ratios$Model == "Survey quasi-Poisson", ]
plot(rt$Ratio, 3:1, xlim = range(c(rt$Lower95, rt$Upper95, 1)), ylim = c(.5, 3.5),
     pch = 19, col = "#287F73", yaxt = "n", ylab = "", xlab = "Ratio of expected activity days",
     main = "Full survey-weighted count model")
axis(2, at = 3:1, labels = c("Age: 10 more years", "Female versus Male", "BMI: 5 higher units"), las = 1)
segments(rt$Lower95, 3:1, rt$Upper95, 3:1, col = "#287F73", lwd = 2)
abline(v = 1, lty = 2, col = "#8E4A3C")
dev.off()

png(file.path(output_dir, "poisson_diagnostics.png"), width = 1600, height = 850, res = 180)
par(mfrow = c(1, 2), mar = c(4.3, 4.4, 3, 1))
plot(mu_p, residuals(poisson_fit, type = "pearson"), pch = 16, cex = .4,
     col = adjustcolor("#456D90", alpha.f = .25), xlab = "Fitted mean days",
     ylab = "Pearson residual", main = "Ordinary Poisson residuals")
abline(h = 0, lty = 2, col = "#8E4A3C")
matplot(0:7, 100 * fit_prob[, c("Observed_weighted", "Survey_Poisson_working")],
        type = "b", pch = c(16, 17), lty = c(1, 2), col = c("#287F73", "#456D90"),
        xlab = "Days per week", ylab = "Percentage", main = "Observed versus working Poisson")
legend("topright", c("Observed weighted", "Survey Poisson working"),
       col = c("#287F73", "#456D90"), pch = c(16, 17), lty = c(1, 2), bty = "n", cex = .75)
dev.off()

summary_values <- data.frame(
  Statistic = c("N_adult", "N_full_design", "N_complete_case", "Raw_days_blanks", "Derived_zeros",
                "Days_imputed", "BMI_imputed", "Days_median", "BMI_median", "Weighted_mean_days",
                "Weighted_mean_SE", "Weighted_variance_days", "Unweighted_mean_days", "Unweighted_variance_days",
                "Poisson_dispersion", "Poisson_AIC", "NB_AIC", "NB_theta", "Design_df",
                "Weighted_zero_percent", "Max_abs_sensitivity_percent", "Survey_mu_min", "Survey_mu_max"),
  Value = c(nrow(clean), nrow(mec), sum(mec$complete_case), raw_blank, derived_zero,
            sum(clean$Days_imputed), sum(clean$BMI_imputed), days_fill$median, bmi_fill$median,
            coef(weighted_mean)[1], SE(weighted_mean)[1], coef(weighted_variance)[1],
            mean(clean$Days), var(clean$Days), poisson_phi, AIC(poisson_fit),
            if (is.null(nb_fit)) NA_real_ else AIC(nb_fit),
            if (is.null(nb_fit)) NA_real_ else nb_fit$theta, degf(design_adult),
            100 * observed[1], max(abs(sensitivity$Relative_difference_percent)), min(mu_s), max(mu_s)))
write.csv(summary_values, file.path(output_dir, "summary_values.csv"), row.names = FALSE)
write.csv(data.frame(Model = names(tail_prob), Probability_above7 = as.numeric(tail_prob)),
          file.path(output_dir, "support_check.csv"), row.names = FALSE)
cat("\nSUMMARY VALUES\n"); print(summary_values, row.names = FALSE)
cat("\nREFLECTION REMINDERS\n")
cat("Median imputation is deterministic and ignores imputation uncertainty; compare complete cases.\n")
cat("Working count models do not respect the seven-day ceiling or establish causal effects.\n")
cat("This is a behavioral companion analysis, not a weight-loss treatment test.\n")
cat("The existing course-project BMI outcome is continuous, so Poisson is not its main model.\n")
cat("\nPACKAGE AND R VERSIONS\n"); print(sessionInfo())
cat("\nOutputs saved in:", normalizePath(output_dir), "\n")
sink()
