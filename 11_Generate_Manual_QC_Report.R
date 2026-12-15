# Name: 11_Generate_Manual_QC_Report.R
# Auth: u.niazi@soton.ac.uk
# Date: 23/09/2025
# Desc: Generates a targeted list of clinical data points for manual quality control
# checks against original RAVE forms. This script uses a random sampling approach
# to create a manageable and systematic QC report.

# --- 0. Sourcing external configuration and utilities scripts ---
source("config.R")
source("00_cosmosDB_utilities.R")

# --- 1. Set the names for the new log files ---
html_report_name <- "manual_qc_report.html"
log_file_name <- "manual_qc_report.txt"

# Initialize the logger for this script
# Assuming a 'create_logger' function exists in a sourced script
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))
logger$report_header("Generating Manual QC Report for Clinical Data")
logger$report_paragraph("This script systematically samples data points for manual cross-referencing with RAVE forms.")

# --- 2. Configuration for QC Sampling ---
# These parameters can be adjusted based on the size of the study and desired check.
study_id <- 1 # <--- UPDATE THIS VALUE WITH YOUR TEST STUDY ID

# Number of distinct clinical variables to select randomly.
number_of_variables_to_sample <- 5

# Number of subjects to sample for each selected variable.
subjects_per_variable_sample <- 5

# --- 3. Main Script Execution ---
logger$log("Attempting to connect to the database...", level = "INFO")
con <- cosmos_login(database = 'cosmos_paper_demo')
if (is.null(con)) {
  logger$log("Connection failed. Exiting script.", level = "ERROR")
  stop("ERROR: Database connection failed.")
}

# NOTE: on.exit() is not used here - at the top level of a script it runs
# immediately and closes the connection. The connection is closed at the end.

# Load the data dictionary to get the RAVE form names.
path_elements_dict_csv <- file.path(output_dir_path, "data_dictionary_elements_EDIT_ME.csv")
if (!file.exists(path_elements_dict_csv)) {
  logger$log(sprintf("Elements data dictionary not found at %s. Cannot add form names to report.", path_elements_dict_csv), level = "WARNING")
  df_elements_dict <- NULL
} else {
  df_elements_dict <- read.csv(path_elements_dict_csv, stringsAsFactors = FALSE)
  logger$log(sprintf("Loaded elements dictionary from: %s", path_elements_dict_csv), level = "INFO")
}

# Get a list of all clinical variables using the provided utility function.
logger$log("Fetching all available clinical variables from the database...", level = "INFO")
available_variables <- cosmos_showAvailableClinicalData(con, study_id)

if (is.null(available_variables) || nrow(available_variables) == 0) {
  logger$log("No clinical data variables found for this study ID. Exiting.", level = "ERROR")
  stop("No clinical data variables found for this study ID.")
}

# --- NEW FILTER ---
# Filter out variables with counts less than the number of subjects we want to sample.
available_variables <- available_variables[available_variables$counts >= subjects_per_variable_sample, ]
logger$log(sprintf("Filtered out variables with fewer than %d records.", subjects_per_variable_sample), level = "INFO")


# Exclude 'Visit_type' from the list of variables to sample.
available_variables <- available_variables[available_variables$Type != 'Visit_type', ]
if (nrow(available_variables) == 0) {
  logger$log("Only 'Visit_type' was found. No other variables to sample. Exiting.", level = "ERROR")
  stop("Only 'Visit_type' was found. No other variables to sample.")
}

# Randomly select a manageable number of variables for the check.
vars_to_check <- available_variables[sample(nrow(available_variables), min(nrow(available_variables), number_of_variables_to_sample)), ]
logger$log(sprintf("Selected %d variables for manual QC.", nrow(vars_to_check)), level = "INFO")
logger$log(paste("Selected variables:", paste(vars_to_check$Type, collapse = ", ")), level = "INFO")

# Initialize an empty data frame to store the final report.
qc_report_df <- data.frame(
  idAnonymised = character(),
  idUnit = character(),
  Rave_Form_Name = character(),
  Clinical_Variable = character(),
  Timepoint = character(),
  Value = character(),
  stringsAsFactors = FALSE
)

# Loop through each selected variable to get a sample of subjects and data.
for (i in 1:nrow(vars_to_check)) {
  var_type <- vars_to_check[i, "Type"]
  
  # Get all data for the current variable.
  all_data_for_var <- cosmos_getClinicalDataForStudy(con, study_id, var_type)
  
  if (is.null(all_data_for_var) || nrow(all_data_for_var) == 0) {
    logger$log(sprintf("No data found for variable: %s. Skipping.", var_type), level = "WARNING")
    next
  }
  
  # Get a list of unique idAnonymised and sample from them.
  unique_anonymised_subjects <- unique(all_data_for_var$idAnonymised)
  subjects_to_sample <- sample(unique_anonymised_subjects, min(length(unique_anonymised_subjects), subjects_per_variable_sample))
  
  # Subset the data to get the sampled records.
  sample_for_report <- all_data_for_var[all_data_for_var$idAnonymised %in% subjects_to_sample, ]
  # in case a subject is present at multiple time points
  # this table can still be large so reduce this to using one value from
  # each subject regardless of time point
  fMask = duplicated(sample_for_report$idAnonymised)
  sample_for_report = sample_for_report[!fMask, ]
  
  # Lookup the RAVE form name from the data dictionary.
  rave_form_name <- "Not Found"
  if (!is.null(df_elements_dict)) {
    match_row <- df_elements_dict[trimws(df_elements_dict$Data_Element_Name) == trimws(var_type), "RAVE_Form_Name"]
    if (length(match_row) > 0) {
      rave_form_name <- match_row[1]
    }
  }
  
  # Rename the dynamic clinical variable column to 'Value'.
  names(sample_for_report)[names(sample_for_report) == var_type] <- "Value"
  
  # Add the Rave_Form_Name and Clinical_Variable columns.
  sample_for_report$Rave_Form_Name <- rave_form_name
  sample_for_report$Clinical_Variable <- var_type
  
  # Rename the timepoint_des column to Timepoint and select final columns for the report.
  colnames(sample_for_report)[colnames(sample_for_report) == "timepoint"] <- "Timepoint"
  
  # Select and reorder columns for the final report.
  sample_for_report <- sample_for_report[, c("idAnonymised", "idUnit", "Rave_Form_Name", "Clinical_Variable", "Timepoint", "Value")]
  
  # Append the sampled data to the main report data frame.
  qc_report_df <- rbind(qc_report_df, sample_for_report)
}

# Remove any duplicate rows that might have been created.
qc_report_df <- unique(qc_report_df)

## UPDATED on 09 April 2026, reading global variable for id prefix
## set in config.R
qc_report_df$idAnonymised = paste0(gcvPrefix, qc_report_df$idAnonymised)

# Save the final report to a CSV file.
output_file <- file.path(output_dir_path, "manual_qc_report.csv")
write.csv(qc_report_df, file = output_file, row.names = FALSE)

logger$log(sprintf("Manual QC report successfully generated and saved to: %s", output_file), level = "INFO")
logger$report_paragraph(sprintf("The manual QC report has been successfully generated.<br>
  **File Path:** %s<br>
  **Total Records to Check:** %d", output_file, nrow(qc_report_df)))

# Finalize the log.
logger$finalize()
dbDisconnect(con)
