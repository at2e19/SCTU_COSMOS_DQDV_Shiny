# Name: 02_Data_Dictionary_from_ALS.R
# Auth: u.niazi@soton.ac.uk
# Date: 21/10/2025
# Desc: Create a list of RAVE forms and associated Data Elements - NERO Trial

# --- R Code (Base R): Creating a Data Dictionary from ALS CSVs ---
# Objective: Load manually exported ALS tabs (Forms to CSVs mapping and Data Elements description)
# into R data frames, serving as the COSMOS data dictionary.

# --- 0. Sourcing external configuration and logger script ---
# This file now contains all file paths and the logger utility functions.
source("config.R")

# Initialize the logger object. This creates the log file and HTML report.
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))

# --- IMPORTANT: Note on file paths ---
# The original script used setwd(). This is generally not good practice.
# The `file.path()` function with the `rave_data_dir_path` from config.R
# is used to create paths in a more robust and platform-independent way.
# The `output_dir_path` is now used to ensure all outputs are in the correct location.

# see config.R for file paths
path_forms_to_csvs <- file.path(als_forms_to_csvs_filename)
path_data_elements <- file.path(als_data_elements_filename)

# --- 1. Load Forms to CSVs Mapping ---
# This file should map RAVE form names to their corresponding CSV export filenames.
# Expected columns: 'FormName', 'CSVFileName' (adjust if yours differ).
logger$report_header("Loading and Processing Data Dictionary Components")
logger$log("Loading ALS Forms to CSVs mapping...", level = "INFO")
logger$report_paragraph("Loading the forms-to-CSVs mapping file, which links form names to their corresponding CSV export filenames.")

if (!file.exists(path_forms_to_csvs)) {
  logger$log(sprintf("Forms to CSVs mapping file not found at %s. Aborting.", path_forms_to_csvs), level = "ERROR")
  stop(sprintf("ERROR: Forms to CSVs mapping file not found at %s. Please check path.", path_forms_to_csvs))
}
df_forms_to_csvs <- read.csv(path_forms_to_csvs, stringsAsFactors = FALSE)

# Rename columns for consistency (adjust if your CSV uses different headers)
# For example, if your CSV has 'RAVE_Form', change 'FormName' to 'RAVE_Form' here.
names(df_forms_to_csvs)[names(df_forms_to_csvs) == "FormName"] <- "RAVE_Form_Name"
names(df_forms_to_csvs)[names(df_forms_to_csvs) == "CSVFileName"] <- "RAVE_CSV_File_Name"

# Keep only the renamed columns and drop all other original columns
df_forms_to_csvs <- df_forms_to_csvs[, c("RAVE_Form_Name", "RAVE_CSV_File_Name")]

# Add 'Critical' column, initialized to NA, for manual marking later
df_forms_to_csvs$Critical <- NA_character_

logger$log("First 5 rows of Forms to CSVs mapping:", level = "INFO")
logger$report_table(head(df_forms_to_csvs), caption = "First 5 rows of Forms to CSVs mapping")


# --- 2. Load Data Elements Description ---
# This file should describe each field within each form.
# Expected columns: 'FormName', 'FieldName', 'Description', 'DataType', 'IsMandatory', 'CodedValues' (adjust if yours differ).
logger$log("Loading ALS Data Elements Description...", level = "INFO")
logger$report_paragraph("Loading the data elements description file, which details each field within each form.")

if (!file.exists(path_data_elements)) {
  logger$log(sprintf("Data Elements description file not found at %s. Aborting.", path_data_elements), level = "ERROR")
  stop(sprintf("ERROR: Data Elements description file not found at %s. Please check path.", path_data_elements))
}
df_data_elements <- read.csv(path_data_elements, stringsAsFactors = FALSE)

# Rename columns for consistency (adjust if your CSV uses different headers)
names(df_data_elements)[names(df_data_elements) == "FormName"] <- "RAVE_Form_Name"
names(df_data_elements)[names(df_data_elements) == "FieldName"] <- "Data_Element_Name"
names(df_data_elements)[names(df_data_elements) == "Description"] <- "Data_Element_Description"
names(df_data_elements)[names(df_data_elements) == "DataType"] <- "Data_Element_Type"
names(df_data_elements)[names(df_data_elements) == "IsMandatory"] <- "Is_Mandatory"
names(df_data_elements)[names(df_data_elements) == "CodedValues"] <- "Allowed_Coded_Values" # Note: Handling complex 'CodedValues' might need manual parsing or a separate lookup table if it's not a simple comma-separated list.

# Keep only the renamed columns and drop all other original columns for df_data_elements
df_data_elements <- df_data_elements[, c(
  "RAVE_Form_Name",
  "Data_Element_Name",
  "Data_Element_Description",
  "Data_Element_Type",
  "Is_Mandatory",
  "Allowed_Coded_Values"
)]

# Add 'Critical' column, initialized to NA, for manual marking later
df_data_elements$Critical <- NA_character_

logger$log("First 5 rows of Data Elements description:", level = "INFO")
logger$report_table(head(df_data_elements), caption = "First 5 rows of Data Elements description")


# --- 3. Save Data Dictionary Objects ---
logger$report_header("Final Output")
logger$report_paragraph("Saving the processed data dictionary components as CSV files for further use.")

# Save as CSV files for easy manual editing and loading in future scripts.
# Storing them in the 'processed' directory.
output_forms_dict_csv_path <- file.path(output_dir_path, "data_dictionary_forms_EDIT_ME.csv")
output_elements_dict_csv_path <- file.path(output_dir_path, "data_dictionary_elements_EDIT_ME.csv")

# Save as CSVs with row.names = FALSE to avoid an extra column of row numbers
write.csv(df_forms_to_csvs, output_forms_dict_csv_path, row.names = FALSE)
write.csv(df_data_elements, output_elements_dict_csv_path, row.names = FALSE)

logger$log(sprintf("Data dictionary components saved as CSVs (PLEASE EDIT MANUALLY):\n - %s\n - %s", output_forms_dict_csv_path, output_elements_dict_csv_path), level = "INFO")
logger$report_paragraph(sprintf("Data dictionary components saved as CSVs (PLEASE EDIT MANUALLY):\n <br> - %s\n <br> - %s\n", basename(output_forms_dict_csv_path), basename(output_elements_dict_csv_path)))
logger$report_paragraph("Please open these CSVs, fill in the 'Critical' column (e.g., 'Y'/'N' or 'TRUE'/'FALSE'), and save them.")

# --- 4. Finalize Logger ---
# This step writes the accumulated log and HTML content to their respective files.
logger$finalize()
