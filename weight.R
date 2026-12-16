# Hannah Dong | DH 5160 | Week 11 Primer Activity
# Topic: Self-reported weight change for AI-supported weight management
# Open this .R file in RStudio, save it, then click Source to run all steps.
# First run requires internet access for missing packages and CDC downloads.
# This script follows the stages described in the supplied Week 11 lectures.
# It is not a line-by-line edit of the unavailable original tutorial .R file.

# 1. Install missing packages once and load them each session --------------
required_packages <- c("haven", "dplyr", "tidyr", "ggplot2")
missing_packages <- required_packages[
  !vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)
]
if (length(missing_packages) > 0) {
  install.packages(missing_packages, repos = "https://cloud.r-project.org")
}
library(haven)
library(dplyr)
library(tidyr)
library(ggplot2)

output_dir <- file.path(getwd(), "Hannah_Dong_Week11_WeightManagement_outputs")
data_dir <- file.path(output_dir, "data")
dir.create(data_dir, recursive = TRUE, showWarnings = FALSE)

# 2. CUSTOMIZATION: basic R examples now use weight, not age and BMI -------
# These demonstration values are illustrative, NOT NHANES findings.
current_weight_lb <- 170
previous_weight_lb <- 180
weight_loss_lb <- previous_weight_lb - current_weight_lb
weight_values <- c(145, 160, 170, 185, 200)
print(weight_loss_lb)
print(weight_values[2])                  # R indexes start at 1.
print(weight_values + 1)                 # Vectorized arithmetic.
print(weight_values[weight_values > 170])

weight_example <- data.frame(
  id = 1:5,
  current_weight_lb = c(145, 160, 170, 185, 200),
  previous_weight_lb = c(150, 155, 170, 195, 202),
  example_only = rep(TRUE, 5)
)
print(weight_example)
str(weight_example)
print(weight_example$current_weight_lb)
print(filter(weight_example, current_weight_lb < previous_weight_lb))

# 3. Download and read the original four files plus ONE new dataset --------
# CUSTOMIZATION: add Weight History (WHQ_J).
# https://wwwn.cdc.gov/Nchs/Data/Nhanes/Public/2017/DataFiles/WHQ_J.htm
base_url <- "https://wwwn.cdc.gov/Nchs/Data/Nhanes/Public/2017/DataFiles"
file_names <- c("DEMO_J", "PAQ_J", "BMX_J", "DIQ_J", "WHQ_J")
for (file_name in file_names) {
  local_file <- file.path(data_dir, paste0(file_name, ".XPT"))
  if (!file.exists(local_file)) {
    download.file(paste0(base_url, "/", file_name, ".XPT"),
      destfile = local_file, mode = "wb", quiet = TRUE)
  }
}
demo <- read_xpt(file.path(data_dir, "DEMO_J.XPT"))
paq <- read_xpt(file.path(data_dir, "PAQ_J.XPT"))
bmx <- read_xpt(file.path(data_dir, "BMX_J.XPT"))
diq <- read_xpt(file.path(data_dir, "DIQ_J.XPT"))
whq <- read_xpt(file.path(data_dir, "WHQ_J.XPT"))

# Inspect selected columns from each file to keep the console readable.
glimpse(select(demo, SEQN, RIDAGEYR))
glimpse(select(paq, SEQN, PAD680))
glimpse(select(bmx, SEQN, BMXBMI))
glimpse(select(diq, SEQN, DIQ010))
glimpse(select(whq, SEQN, WHD020, WHD050))

# 4. Merge using SEQN -----------------------------------------------------
# Retain the tutorial's four-file inner-join workflow. Matching in these
# files is required; this choice narrows the sample before weight cleaning.
stopifnot(!anyDuplicated(demo$SEQN), !anyDuplicated(paq$SEQN),
          !anyDuplicated(bmx$SEQN), !anyDuplicated(diq$SEQN),
          !anyDuplicated(whq$SEQN))
nhanes_original <- demo %>%
  select(SEQN, RIDAGEYR) %>%
  inner_join(select(paq, SEQN, PAD680), by = "SEQN") %>%
  inner_join(select(bmx, SEQN, BMXBMI), by = "SEQN") %>%
  inner_join(select(diq, SEQN, DIQ010), by = "SEQN")
nhanes <- nhanes_original %>%
  left_join(select(whq, SEQN, WHD020, WHD050), by = "SEQN")
stopifnot(nrow(nhanes) == nrow(nhanes_original))

# 5. CUSTOMIZATION: replace age/BMI with two Weight History indicators ------
# WHD020: current SELF-REPORTED weight, pounds.
# WHD050: SELF-REPORTED weight one year ago, pounds.
# CDC codes 7777 (refused) and 9999 (don't know) are not real weights.
# The questionnaire requests pre-pregnancy weight where applicable.
clean_weight <- function(x) {
  x <- as.numeric(x)
  x[is.na(x) | x %in% c(7777, 9999) | x <= 0] <- NA_real_
  x
}

# These bins are descriptive, NOT clinical thresholds or treatment goals.
weight_change_group <- function(loss_lb) {
  factor(case_when(
    is.na(loss_lb) ~ NA_character_,
    loss_lb >= 5 ~ "Loss of 5 lb or more",
    loss_lb <= -5 ~ "Gain of 5 lb or more",
    TRUE ~ "Change under 5 lb"
  ), levels = c("Loss of 5 lb or more", "Change under 5 lb", "Gain of 5 lb or more"))
}

# Simple checks cover missing codes, invalid weights, and bin boundaries.
stopifnot(identical(clean_weight(c(NA, 7777, 9999, 0, -1, 170)),
                    c(NA_real_, NA_real_, NA_real_, NA_real_, NA_real_, 170)))
stopifnot(identical(as.character(weight_change_group(c(5, 4.9, 0, -4.9, -5))),
                    c("Loss of 5 lb or more", "Change under 5 lb", "Change under 5 lb",
                      "Change under 5 lb", "Gain of 5 lb or more")))

# Age is used only to select adults, NOT as an indicator in this analysis.
adults <- nhanes %>% filter(RIDAGEYR >= 20)
missing_summary <- data.frame(
  Indicator = c("Current weight", "Weight one year ago"),
  Missing = c(sum(is.na(adults$WHD020)), sum(is.na(adults$WHD050))),
  Refused = c(sum(adults$WHD020 == 7777, na.rm = TRUE),
              sum(adults$WHD050 == 7777, na.rm = TRUE)),
  Dont_know = c(sum(adults$WHD020 == 9999, na.rm = TRUE),
                sum(adults$WHD050 == 9999, na.rm = TRUE))
)
weight_data <- adults %>%
  mutate(current_weight_lb = clean_weight(WHD020),
         previous_weight_lb = clean_weight(WHD050)) %>%
  filter(!is.na(current_weight_lb), !is.na(previous_weight_lb)) %>%
  mutate(
    # Positive = reported net loss; negative = reported net gain.
    weight_loss_lb = previous_weight_lb - current_weight_lb,
    weight_loss_percent = 100 * weight_loss_lb / previous_weight_lb,
    change_group = weight_change_group(weight_loss_lb),
    # Analytic bands replace the tutorial's age bands. No health judgment.
    previous_weight_group = factor(case_when(
      previous_weight_lb < 150 ~ "Under 150 lb",
      previous_weight_lb < 200 ~ "150 to under 200 lb",
      TRUE ~ "200 lb or more"
    ), levels = c("Under 150 lb", "150 to under 200 lb", "200 lb or more"))
  ) %>%
  select(SEQN, current_weight_lb, previous_weight_lb, weight_loss_lb,
         weight_loss_percent, change_group, previous_weight_group)
sample_flow <- data.frame(
  Stage = c("Original four files merged", "Adults age 20 or older",
            "Paired valid weight sample", "Adults excluded for missing weight"),
  N = c(nrow(nhanes_original), nrow(adults), nrow(weight_data),
        nrow(adults) - nrow(weight_data))
)
print(sample_flow)
print(missing_summary)
glimpse(weight_data)
print(head(weight_data))

# 6. Descriptive statistics, categories, and group summaries ----------------
print(summary(weight_data$current_weight_lb))
print(summary(weight_data$previous_weight_lb))
print(summary(weight_data$weight_loss_lb))
weight_long <- weight_data %>%
  select(SEQN, current_weight_lb, previous_weight_lb) %>%
  pivot_longer(cols = c(current_weight_lb, previous_weight_lb),
               names_to = "Indicator", values_to = "Weight_lb") %>%
  mutate(Indicator = factor(Indicator,
    levels = c("current_weight_lb", "previous_weight_lb"),
    labels = c("Current self-reported weight", "Self-reported weight one year ago")))
weight_summary <- weight_long %>%
  group_by(Indicator) %>%
  summarise(N = n(), Mean = mean(Weight_lb), SD = sd(Weight_lb),
    Minimum = min(Weight_lb), Q1 = unname(quantile(Weight_lb, 0.25)),
    Median = median(Weight_lb), Q3 = unname(quantile(Weight_lb, 0.75)),
    Maximum = max(Weight_lb), .groups = "drop")
change_counts <- weight_data %>%
  count(change_group, .drop = FALSE) %>%
  mutate(Percent = 100 * n / sum(n))
group_summary <- weight_data %>%
  group_by(previous_weight_group, .drop = FALSE) %>%
  summarise(N = n(), Mean_current_lb = mean(current_weight_lb),
    Median_current_lb = median(current_weight_lb), .groups = "drop")
change_summary <- weight_data %>%
  summarise(N = n(), Mean_loss_lb = mean(weight_loss_lb),
    Median_loss_lb = median(weight_loss_lb), SD_loss_lb = sd(weight_loss_lb),
    Mean_loss_percent = mean(weight_loss_percent),
    Any_loss = sum(weight_loss_lb > 0), No_net_change = sum(weight_loss_lb == 0),
    Any_gain = sum(weight_loss_lb < 0))
print(weight_summary)
print(change_counts)
print(group_summary)
print(change_summary)

# 7. CUSTOMIZATION: plot the new indicators and derived weight change ------
plot_note <- paste0("NHANES 2017-2018 | Unweighted paired adult sample n = ",
                    format(nrow(weight_data), big.mark = ","))
box_plot <- ggplot(weight_data,
    aes(x = previous_weight_group, y = current_weight_lb)) +
  geom_boxplot(fill = "#8EBEAA", outlier.alpha = 0.35) +
  labs(title = "Current weight by weight one year ago",
       x = "Self-reported weight one year ago", y = "Current self-reported weight in pounds",
       caption = plot_note) +
  theme_minimal(base_size = 12) +
  theme(plot.title = element_text(face = "bold"), panel.grid.minor = element_blank())
print(box_plot)

change_plot <- ggplot(weight_data, aes(x = weight_loss_lb)) +
  geom_histogram(binwidth = 5, boundary = 2.5, fill = "#347C93", color = "white") +
  geom_vline(xintercept = 0, linetype = "dashed", color = "#963B32", linewidth = 0.7) +
  labs(title = "Reported weight change over the previous year",
       subtitle = "Positive values indicate net loss; negative values indicate net gain",
       x = "Weight one year ago minus current weight in pounds", y = "Participants",
       caption = plot_note) +
  theme_minimal(base_size = 12) +
  theme(plot.title = element_text(face = "bold"), panel.grid.minor = element_blank())
print(change_plot)

# 8. Save outputs for the Word summary ------------------------------------
write.csv(sample_flow, file.path(output_dir, "sample_flow.csv"), row.names = FALSE)
write.csv(missing_summary, file.path(output_dir, "missing_summary.csv"), row.names = FALSE)
write.csv(weight_summary, file.path(output_dir, "weight_summary.csv"), row.names = FALSE)
write.csv(change_counts, file.path(output_dir, "weight_change_counts.csv"), row.names = FALSE)
write.csv(group_summary, file.path(output_dir, "current_weight_by_prior_group.csv"), row.names = FALSE)
write.csv(change_summary, file.path(output_dir, "weight_change_summary.csv"), row.names = FALSE)
write.csv(weight_data, file.path(output_dir, "cleaned_paired_weight_data.csv"), row.names = FALSE)
ggsave(file.path(output_dir, "current_weight_by_prior_weight.png"),
       box_plot, width = 8, height = 4.2, dpi = 300)
ggsave(file.path(output_dir, "reported_weight_change.png"),
       change_plot, width = 8, height = 4.2, dpi = 300)
writeLines(capture.output(sessionInfo()), file.path(output_dir, "R_session_info.txt"))
cat("\nResults saved in:", normalizePath(output_dir), "\n")

# Interpretation and connection to AI-supported weight management ---------
# This exercise prepares and visualizes historical weight information.
# Such data could inform future trajectory displays or data-quality checks.
# It does NOT train an AI model or test whether an AI application works.
# Weight change is retrospective and self-reported, not measured follow-up.
# We cannot infer that loss was intentional, desirable, or intervention-caused.
# WHQ070 is not used: skipped questions must not be silently coded as "no".
# Results are unweighted and apply to this selected sample, not all US adults.
# Future prediction must exclude information unavailable at prediction time.
