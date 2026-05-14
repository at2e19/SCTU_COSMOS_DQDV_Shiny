# Name: 06_Focused_Data_Quality_Checks.R
# Auth: u.niazi@soton.ac.uk
# Date: 21/11/2025
# Desc: Performs focused data quality checks on RAVE data elements marked as 'Critical'
#       in the data dictionary, including completeness, data type/format, range/outlier,
#       and coded value/frequency anomaly checks.
#       -- for NERO Trial

# --- R Code (Base R): Focused Data Quality Checks ---
# Objective: Systematically validate critical data elements from RAVE forms
# based on definitions in the data dictionary, and generate a detailed report
# of identified data quality issues.


# --- 0. Sourcing external configuration and logger script ---
# The config.R file provides the paths and logger function.
source("config.R")

# Initialize the logger object using the functions from config.R.
# The paths for the report and log file are defined in config.R.
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))
logger$report_header("Processing Focused Data Quality Checks on Critical Elements")
logger$report_paragraph("This script performs a series of automated data quality checks on elements marked as 'Critical' in the data dictionary. It validates for completeness, data type/format, range issues, and coded value anomalies, producing a detailed report of all identified issues.")

# The working directory is now set via paths in config.R, so this manual call is not needed
# gcwd = getwd()
# setwd('J:/CTU STATISTICS AREA/13 Bioinformatics data sharing/Stats data dump/CONFIRM')

# IMPORTANT: Adjust these paths to your actual directories
# These paths are now defined in config.R:
# rave_data_dir <- "Raw data for final analysis/from database/"
# output_dir <- "Validation_testing/"

# Ensure the output directory exists
if (!dir.exists(output_dir_path)) {
  dir.create(output_dir_path, recursive = TRUE)
}
logger$log(sprintf("Output directory is: %s", output_dir_path), level = "INFO")


# --- Helper Function for Robust CSV Loading and Initial Cleaning ---
# This function loads a RAVE CSV, renames 'Subject' to 'Subject_ID',
# trims whitespace, and converts empty strings/whitespace-only strings to NA.
load_and_clean_rave_form <- function(file_path) {
  if (!file.exists(file_path)) {
    logger$log(sprintf("File not found for %s. Skipping load.", basename(file_path)), level = "INFO")
    return(NULL)
  }
  
  logger$log(sprintf("Loading and cleaning %s...", basename(file_path)), level = "INFO")
  df <- tryCatch({
    read.csv(file_path, stringsAsFactors = FALSE)
  }, error = function(e) {
    logger$log(sprintf("Could not read %s. Skipping. Error: %s", basename(file_path), e$message), level = "WARNING")
    return(NULL)
  })
  
  if (is.null(df)) {
    return(NULL)
  }
  
  # Rename 'Subject' to 'Subject_ID' for consistency if present
  if ("Subject" %in% colnames(df)) {
    names(df)[names(df) == "Subject"] <- "Subject_ID"
    df$Subject_ID <- trimws(df$Subject_ID)
  } else {
    # If no Subject column, still proceed but note it (some forms might not have it)
    # For DQ checks, we generally need Subject_ID for reporting.
    # If a critical element is in a form without Subject_ID, it will still be checked,
    # but the report will have NA for Subject_ID.
    logger$log(sprintf("'Subject' column not found in %s.", basename(file_path)), level = "INFO")
  }
  
  # Handle NA values in Folder column by replacing with 'cross-sectional' if present
  if ("Folder" %in% colnames(df)) {
    df$Folder <- trimws(df$Folder)
    if (any(is.na(df$Folder))) {
      df$Folder[is.na(df$Folder)] <- "cross-sectional"
    }
  } else {
    # If no Folder column, add one as 'cross-sectional' for consistency in reporting
    df$Folder <- "cross-sectional"
  }
  
  # Convert empty strings/whitespace-only strings to NA for all character columns
  for (col_name in colnames(df)) {
    if (is.character(df[[col_name]])) {
      df[[col_name]][trimws(df[[col_name]]) == ""] <- NA
    }
  }
  
  return(df)
}

# --- Load Data Dictionary Components ---
path_forms_dict_csv <- file.path(output_dir_path, "data_dictionary_forms_EDIT_ME.csv")
path_elements_dict_csv <- file.path(output_dir_path, "data_dictionary_elements_EDIT_ME.csv")

if (!file.exists(path_forms_dict_csv)) {
  logger$log(sprintf("Forms data dictionary not found at %s. Please run the Data Dictionary Creation script and ensure it's saved.", path_forms_dict_csv), level = "ERROR")
  stop(sprintf("ERROR: Forms data dictionary not found at %s. Please run the Data Dictionary Creation script and ensure it's saved.", path_forms_dict_csv))
}
if (!file.exists(path_elements_dict_csv)) {
  logger$log(sprintf("Elements data dictionary not found at %s. Please ensure you have run the Data Dictionary Creation script, manually marked 'Critical' elements, and saved it.", path_elements_dict_csv), level = "ERROR")
  stop(sprintf("ERROR: Elements data dictionary not found at %s. Please ensure you have run the Data Dictionary Creation script, manually marked 'Critical' elements, and saved it.", path_elements_dict_csv))
}

df_forms_dict <- read.csv(path_forms_dict_csv, stringsAsFactors = FALSE)
df_elements_dict <- read.csv(path_elements_dict_csv, stringsAsFactors = FALSE)

logger$log(sprintf("Loaded forms dictionary from: %s", path_forms_dict_csv), level = "INFO")
logger$log(sprintf("Loaded elements dictionary from: %s", path_elements_dict_csv), level = "INFO")

# Get a list of all CSV files in the RAVE data directory (case-insensitive)
rave_csv_files <- list.files(rave_data_dir_path, pattern = "\\.csv$|\\.CSV$", full.names = TRUE)
if (length(rave_csv_files) == 0) {
  logger$log(sprintf("No CSV files found in the specified RAVE data directory: %s. Please check the 'rave_data_dir_path' path.", rave_data_dir_path), level = "ERROR")
  stop(sprintf("ERROR: No CSV files found in the specified RAVE data directory: %s. Please check the 'rave_data_dir_path' path.", rave_data_dir_path))
}

# --- Prepare Critical Elements for Validation ---
# Filter for critical elements (where 'Critical' column is 'Y'/'YES'/'Yes')
critical_elements_df <- subset(df_elements_dict, toupper(trimws(Critical)) %in% c("Y", "YES"))

if (nrow(critical_elements_df) == 0) {
  logger$log("No data elements marked as 'Critical' (Y) in data_dictionary_elements_EDIT_ME.csv. Please mark critical elements manually and re-run.", level = "ERROR")
  stop("ERROR: No data elements marked as 'Critical' (Y) in data_dictionary_elements_EDIT_ME.csv. Please mark critical elements manually and re-run.")
}

logger$log(sprintf("Found %d critical data elements for validation.", nrow(critical_elements_df)), level = "INFO")
logger$report_paragraph("First 5 critical elements:")
logger$report_table(head(critical_elements_df, 5), caption = "First 5 critical data elements")


# Initialize an empty data frame to store all detected data quality issues
dq_issues_report <- data.frame(
  Subject_ID = character(0),
  Form_Name = character(0),
  Data_Element_Name = character(0),
  Folder = character(0),
  Issue_Type = character(0),
  Actual_Value = character(0),
  Expected_Value_or_Rule = character(0),
  Source_File = character(0),
  stringsAsFactors = FALSE
)

# --- Iterate and Validate Critical Data Elements ---
logger$log("Starting data quality validation for critical elements...", level = "INFO")

# Get unique forms that contain critical elements (these will be short codes like "IE", "SC")
forms_with_critical_elements <- unique(critical_elements_df$RAVE_Form_Name)

for (form_name in forms_with_critical_elements) {
  # Find the corresponding CSV file name (case-insensitive)
  # Corrected: Match the short form_name (e.g., "IE") against RAVE_CSV_File_Name in df_forms_dict
  csv_file_name_row <- subset(df_forms_dict, toupper(trimws(RAVE_CSV_File_Name)) == toupper(trimws(form_name)))
  
  if (nrow(csv_file_name_row) == 0) {
    logger$log(sprintf("Form CSV file for short code '%s' not found in forms dictionary mapping. Skipping.", form_name), level = "WARNING")
    next
  }
  
  csv_file_base <- csv_file_name_row$RAVE_CSV_File_Name[1]
  
  # --- Corrected logic for constructing csv_file_path to handle case sensitivity of extension ---
  # Find the actual file path from the list of all RAVE CSVs, handling case sensitivity of extension.
  # This ensures we pick up files like "DM.CSV" if they exist.
  target_base_name_lower <- tolower(trimws(csv_file_base))
  
  # Search for files that end with the base name (case-insensitive) followed by .csv or .CSV
  matched_file_paths <- rave_csv_files[
    grepl(paste0("/", target_base_name_lower, "\\.csv$"), tolower(rave_csv_files), ignore.case = TRUE)
  ]
  
  if (length(matched_file_paths) == 0) {
    logger$log(sprintf("No RAVE CSV file found on disk matching short code '%s' (e.g., %s.csv or %s.CSV). Skipping form validation.", form_name, csv_file_base, csv_file_base), level = "WARNING")
    next
  } else if (length(matched_file_paths) > 1) {
    logger$log(sprintf("Multiple RAVE CSV files found on disk matching short code '%s'. Using the first one: %s", form_name, matched_file_paths[1]), level = "WARNING")
    csv_file_path <- matched_file_paths[1]
  } else {
    csv_file_path <- matched_file_paths[1]
  }
  # --- End of corrected logic ---
  
  df_form <- load_and_clean_rave_form(csv_file_path)
  
  if (is.null(df_form)) {
    next # Skip if form could not be loaded
  }
  
  # Get critical elements specific to this form
  critical_elements_in_form <- subset(critical_elements_df, toupper(trimws(RAVE_Form_Name)) == toupper(trimws(form_name)))
  
  # Identify actual columns in the loaded form that are critical elements
  cols_to_validate <- intersect(colnames(df_form), critical_elements_in_form$Data_Element_Name)
  
  if (length(cols_to_validate) == 0) {
    logger$log(sprintf("No critical data element columns found in %s for form short code %s. Skipping detailed checks for this form.", csv_file_base, form_name), level = "INFO")
    next
  }
  
  logger$log(sprintf("Validating critical elements in form '%s' (CSV: %s)...", form_name, basename(csv_file_path)), level = "INFO")
  
  # Loop through each record (row) in the form
  for (row_idx in 1:nrow(df_form)) {
    subject_id <- df_form$Subject_ID[row_idx]
    folder <- df_form$Folder[row_idx]
    
    # Loop through each critical data element (column) for this record
    for (col_name in cols_to_validate) {
      element_meta <- subset(critical_elements_in_form, Data_Element_Name == col_name)
      
      # Ensure metadata is found (should always be if col_name is in critical_elements_in_form)
      if (nrow(element_meta) == 0) {
        next
      }
      
      data_element_type <- trimws(element_meta$Data_Element_Type[1])
      is_mandatory <- toupper(trimws(element_meta$Is_Mandatory[1])) # Convert to uppercase for consistent check
      allowed_coded_values_str <- trimws(element_meta$Allowed_Coded_Values[1])
      
      current_value <- df_form[[col_name]][row_idx]
      
      # Convert current_value to character for consistent reporting, especially if NA
      current_value_char <- as.character(current_value) 
      if (is.na(current_value)) {
        current_value_char <- "NA"
      } else if (current_value_char == "") { # Should be NA due to initial cleaning, but safety check
        current_value_char <- "EMPTY_STRING"
      }
      
      # --- Check 1: Completeness (Mandatory Fields) ---
      # Check if 'Is_Mandatory' is 'Y' or 'TRUE' (case-insensitive)
      if ((is_mandatory == 'Y' || is_mandatory == 'TRUE') && is.na(current_value)) {
        dq_issues_report <- rbind(dq_issues_report, data.frame(
          Subject_ID = subject_id,
          Form_Name = form_name,
          Data_Element_Name = col_name,
          Folder = folder,
          Issue_Type = "Missing Mandatory Data",
          Actual_Value = current_value_char,
          Expected_Value_or_Rule = "Not NA (Mandatory)",
          Source_File = basename(csv_file_path),
          stringsAsFactors = FALSE
        ))
      }
      
      # Skip further checks if value is NA (unless it's a type check that tolerates NA for conversion)
      if (is.na(current_value)) {
        next
      }
      
      # --- Check 2: Data Type & Format Validity ---
      value_for_numeric_checks <- NA # Initialize for potential numeric conversion
      
      if (data_element_type %in% c('Numeric', 'Integer', 'Decimal')) {
        suppressWarnings({ # Suppress warnings for NAs introduced by coercion
          converted_value <- as.numeric(current_value)
        })
        if (is.na(converted_value) && !is.na(current_value)) { # If conversion failed but original wasn't NA
          dq_issues_report <- rbind(dq_issues_report, data.frame(
            Subject_ID = subject_id,
            Form_Name = form_name,
            Data_Element_Name = col_name,
            Folder = folder,
            Issue_Type = "Invalid Data Type/Format",
            Actual_Value = current_value_char,
            Expected_Value_or_Rule = paste0("Convertible to ", data_element_type),
            Source_File = basename(csv_file_path),
            stringsAsFactors = FALSE
          ))
        } else {
          value_for_numeric_checks <- converted_value
        }
      } else if (data_element_type == 'DateTime') {
        # Attempt to parse common date/datetime formats. Add more as needed.
        parsed_date <- as.Date(strptime(current_value, format = "%d%b%Y:%H:%M:%OS")) # For DDMONYYYY:HH:MM:SS.ms
        if (is.na(parsed_date)) {
          parsed_date <- as.Date(strptime(current_value, format = "%Y-%m-%d")) # For YYYY-MM-DD
        }
        if (is.na(parsed_date)) {
          dq_issues_report <- rbind(dq_issues_report, data.frame(
            Subject_ID = subject_id,
            Form_Name = form_name,
            Data_Element_Name = col_name,
            Folder = folder,
            Issue_Type = "Invalid Date/Time Format",
            Actual_Value = current_value_char,
            Expected_Value_or_Rule = "Valid Date/Time",
            Source_File = basename(csv_file_path),
            stringsAsFactors = FALSE
          ))
        } else {
          # For DateTime, we convert to numeric for internal consistency,
          # but will *not* apply generic outlier detection to it in Check 3.
          value_for_numeric_checks <- as.numeric(parsed_date) 
        }
      } else if (data_element_type == 'Boolean') {
        valid_booleans <- c("YES", "NO", "TRUE", "FALSE", "1", "0")
        if (!(toupper(current_value) %in% valid_booleans)) {
          dq_issues_report <- rbind(dq_issues_report, data.frame(
            Subject_ID = subject_id,
            Form_Name = form_name,
            Data_Element_Name = col_name,
            Folder = folder,
            Issue_Type = "Invalid Boolean Value",
            Actual_Value = current_value_char,
            Expected_Value_or_Rule = paste0("One of: ", paste(valid_booleans, collapse = ", ")),
            Source_File = basename(csv_file_path),
            stringsAsFactors = FALSE
          ))
        }
      } else if (data_element_type == 'Text') {
        # Check if 'Text' field contains numeric data (e.g., Age, Enzyme_Level)
        if (grepl("^[-+]?[0-9.]+$", current_value)) {
          suppressWarnings({ # Suppress warnings for NAs introduced by coercion
            converted_value <- as.numeric(current_value)
          })
          if (!is.na(converted_value)) { # If it converted cleanly
            value_for_numeric_checks <- converted_value
          }
        }
        # No specific "invalid text format" check for free text, but could add length/char checks here
      }
      
      # --- Check 3: Numeric/Date Range Validity (Per-row) ---
      # This check applies if the value was successfully converted to numeric (or was numeric type)
      if (!is.na(value_for_numeric_checks)) {
        # Specific Demographic Ranges (e.g., Age)
        if (col_name == "AGE" || col_name == "AGE_IN_YEARS") { # Adjust column names as per your dictionary
          if (value_for_numeric_checks < 1 || value_for_numeric_checks > 100) {
            dq_issues_report <- rbind(dq_issues_report, data.frame(
              Subject_ID = subject_id,
              Form_Name = form_name,
              Data_Element_Name = col_name,
              Folder = folder,
              Issue_Type = "Value Out of Expected Range",
              Actual_Value = current_value_char,
              Expected_Value_or_Rule = "Age between 1 and 100",
              Source_File = basename(csv_file_path),
              stringsAsFactors = FALSE
            ))
          }
        }
      }
      
      # --- Check 4: Coded Value Validity (Per-row, if literal list provided) ---
      # Applies to DropDownList, Boolean, RadioButton, and de facto categorical Text fields
      if (data_element_type %in% c('DropDownList', 'Boolean', 'RadioButton') || 
          (data_element_type == 'Text' && !is.na(allowed_coded_values_str) && allowed_coded_values_str != "")) {
        
        # Initial Check (if Allowed_Coded_Values is a literal list and contains delimiters)
        # Only attempt to parse if the string contains a known delimiter (semi-colon or forward slash)
        if (!is.na(allowed_coded_values_str) && allowed_coded_values_str != "" &&
            (grepl(";", allowed_coded_values_str) || grepl("/", allowed_coded_values_str))) {
          
          # Split by either semi-colon or forward slash
          allowed_values <- unlist(strsplit(allowed_coded_values_str, "[;/]"))
          allowed_values <- trimws(allowed_values) # Trim whitespace from allowed values
          
          if (!(current_value %in% allowed_values)) {
            dq_issues_report <- rbind(dq_issues_report, data.frame(
              Subject_ID = subject_id,
              Form_Name = form_name,
              Data_Element_Name = col_name,
              Folder = folder,
              Issue_Type = "Invalid Coded Value",
              Actual_Value = current_value_char,
              Expected_Value_or_Rule = paste0("One of: ", paste(allowed_values, collapse = "; ")),
              Source_File = basename(csv_file_path),
              stringsAsFactors = FALSE
            ))
          }
        }
        # Frequency Distribution Review (and general outlier detection for numeric-like text)
        # will be handled in a separate post-loop section for efficiency and column-wise analysis.
      }
    } # End loop through cols_to_validate
  } # End loop through rows
  
  # --- Post-loop: Frequency Distribution Review and Outlier Detection (Column-wise) ---
  for (col_name in cols_to_validate) {
    element_meta <- subset(critical_elements_in_form, Data_Element_Name == col_name)
    data_element_type <- trimws(element_meta$Data_Element_Type[1])
    current_column_values <- df_form[[col_name]]
    non_na_values <- current_column_values[!is.na(current_column_values)]
    
    if (length(non_na_values) == 0) {
      next # No data to check for this column
    }
    
    # Determine if a 'Text' column is primarily numeric-like or truly categorical/free text
    is_column_primarily_numeric_text <- FALSE
    if (data_element_type == 'Text') {
      # Check if all non-NA values in the 'Text' column look like numbers
      if (all(grepl("^[-+]?[0-9.]+$", non_na_values))) {
        is_column_primarily_numeric_text <- TRUE
      }
    }
    
    # --- Outlier Detection for Numeric-like types (excluding DateTime) ---
    # Only apply outlier detection if the data type is explicitly numeric, integer, decimal,
    # or a 'Text' column that has been identified as primarily numeric-like.
    if (data_element_type %in% c('Numeric', 'Integer', 'Decimal') || is_column_primarily_numeric_text) {
      
      suppressWarnings({
        numeric_values <- as.numeric(non_na_values)
      })
      numeric_values <- numeric_values[!is.na(numeric_values)] # Remove NAs from conversion failure
      
      if (length(numeric_values) > 5) { # Need enough data points for meaningful outlier detection
        # IQR method for outliers
        Q1 <- quantile(numeric_values, 0.25, na.rm = TRUE)
        Q3 <- quantile(numeric_values, 0.75, na.rm = TRUE)
        IQR_val <- Q3 - Q1
        lower_bound_iqr <- Q1 - 1.5 * IQR_val
        upper_bound_iqr <- Q3 + 1.5 * IQR_val
        
        outliers_iqr <- numeric_values[numeric_values < lower_bound_iqr | numeric_values > upper_bound_iqr]
        
        # 3-SD method for outliers (alternative/additional)
        mean_val <- mean(numeric_values, na.rm = TRUE)
        sd_val <- sd(numeric_values, na.rm = TRUE)
        lower_bound_sd <- mean_val - 3 * sd_val
        upper_bound_sd <- mean_val + 3 * sd_val
        outliers_sd <- numeric_values[numeric_values < lower_bound_sd | numeric_values > upper_bound_sd]
        
        # Combine unique outliers from both methods
        all_outliers <- unique(c(outliers_iqr, outliers_sd))
        
        if (length(all_outliers) > 0) {
          for (outlier_val in all_outliers) {
            # Find specific rows in the original column where these outliers occur
            # Use current_column_values (which includes NAs) for accurate indexing
            outlier_rows_indices <- which(current_column_values == outlier_val & !is.na(current_column_values))
            for (idx in outlier_rows_indices) {
              dq_issues_report <- rbind(dq_issues_report, data.frame(
                Subject_ID = df_form$Subject_ID[idx],
                Form_Name = form_name,
                Data_Element_Name = col_name,
                Folder = df_form$Folder[idx],
                Issue_Type = "Potential Outlier (Numeric)",
                Actual_Value = as.character(outlier_val),
                Expected_Value_or_Rule = "Within expected range/distribution",
                Source_File = basename(csv_file_path),
                stringsAsFactors = FALSE
              ))
            }
          }
        }
      }
    }
    
    # --- Frequency Distribution Review for Categorical/Text fields ---
    # Only if not primarily numeric
    if (data_element_type %in% c('DropDownList', 'Boolean', 'RadioButton') || 
        (data_element_type == 'Text' && !is_column_primarily_numeric_text)) { # If Text and NOT primarily numeric
      
      freq_table <- table(non_na_values)
      
      # Define a threshold for "uncommon" (e.g., appearing less than 3 times, or < 1% of non-missing values)
      # Adjust this threshold based on trial size and expected data variability
      uncommon_threshold_count <- 3 # Example: flag if value appears less than 3 times
      
      uncommon_values <- names(freq_table[freq_table < uncommon_threshold_count])
      
      if (length(uncommon_values) > 0) {
        # Find specific rows where these uncommon values occur to report them
        for (uncommon_val in uncommon_values) {
          uncommon_rows_indices <- which(current_column_values == uncommon_val & !is.na(current_column_values))
          for (idx in uncommon_rows_indices) {
            dq_issues_report <- rbind(dq_issues_report, data.frame(
              Subject_ID = df_form$Subject_ID[idx],
              Form_Name = form_name,
              Data_Element_Name = col_name,
              Folder = df_form$Folder[idx],
              Issue_Type = "Uncommon Coded Value (Potential Typo/New Code)",
              Actual_Value = as.character(uncommon_val),
              Expected_Value_or_Rule = paste0("Frequency < ", uncommon_threshold_count),
              Source_File = basename(csv_file_path),
              stringsAsFactors = FALSE
            ))
          }
        }
      }
    }
  }
} # End loop through forms_with_critical_elements

# --- Consolidate and Report Issues ---
logger$report_header("Data Quality Check Summary")

if (nrow(dq_issues_report) == 0) {
  logger$report_paragraph("<b>SUCCESS:</b> No data quality issues found for critical elements.")
  logger$log("No data quality issues found.", level = "INFO")
} else {
  logger$report_paragraph(sprintf("Found a total of <b>%d</b> data quality issues for critical elements.", nrow(dq_issues_report)))
  logger$log(sprintf("Found a total of %d data quality issues for critical elements.", nrow(dq_issues_report)), level = "INFO")
  
  # Generate summary statistics
  summary_by_type <- as.data.frame(table(dq_issues_report$Issue_Type))
  names(summary_by_type) <- c("Issue_Type", "Count")
  logger$report_paragraph("Issues by Type:")
  logger$report_table(summary_by_type, caption = "Summary of issues by type")
  logger$log("Issues by Type:\n", level = "INFO")
  logger$log(paste(capture.output(print(summary_by_type)), collapse = "\n"), level = "INFO")
  
  summary_by_element <- as.data.frame(table(dq_issues_report$Data_Element_Name, dq_issues_report$Issue_Type))
  names(summary_by_element) <- c("Data_Element_Name", "Issue_Type", "Count")
  logger$report_paragraph("Issues by Data Element and Type (top 10):")
  logger$report_table(head(summary_by_element[order(summary_by_element$Count, decreasing = TRUE), ], 10), caption = "Top 10 issues by data element and type")
  logger$log("Issues by Data Element and Type (top 10):\n", level = "INFO")
  logger$log(paste(capture.output(print(head(summary_by_element[order(summary_by_element$Count, decreasing = TRUE), ], 10))), collapse = "\n"), level = "INFO")
  
  summary_by_subject <- as.data.frame(table(dq_issues_report$Subject_ID, dq_issues_report$Issue_Type))
  names(summary_by_subject) <- c("Subject_ID", "Issue_Type", "Count")
  logger$report_paragraph("Issues by Subject and Type (top 10):")
  logger$report_table(head(summary_by_subject[order(summary_by_subject$Count, decreasing = TRUE), ], 10), caption = "Top 10 issues by subject and type")
  logger$log("Issues by Subject and Type (top 10):\n", level = "INFO")
  logger$log(paste(capture.output(print(head(summary_by_subject[order(summary_by_subject$Count, decreasing = TRUE), ], 10))), collapse = "\n"), level = "INFO")
  
  # Save detailed report
  output_issues_csv <- file.path(output_dir_path, "DQ_Issues_Report_Critical_Elements.csv")
  write.csv(dq_issues_report, output_issues_csv, row.names = FALSE)
  logger$report_paragraph(sprintf("Detailed data quality issues report saved to: <br> %s", basename(output_issues_csv)))
  logger$log(sprintf("Detailed report saved to: %s", output_issues_csv), level = "INFO")
  
  # The text file summary is now redundant with the HTML report and logger, but kept if desired for external use.
  # output_summary_txt <- paste0(output_dir, "DQ_Summary_Critical_Elements.txt")
  # sink(output_summary_txt) 
  # old_max_print <- getOption("max.print")
  # options(max.print = 999999)
  # ... (text file report content)
  # options(max.print = old_max_print)
  # sink()
  # cat(sprintf("Data quality summary report saved to: %s\n", output_summary_txt))
  
  logger$report_paragraph("Data quality summary and detailed issues reports have been generated.")
}

logger$log("Script finished successfully.", level = "INFO")
logger$finalize()
logger$close()
