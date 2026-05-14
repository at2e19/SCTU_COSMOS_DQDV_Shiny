# Name: 05_Subject_Folder_Data_Field_Count.R
# Auth: u.niazi@soton.ac.uk
# Date: 22/10/2025
# Desc: calculates a count of number of data points (excluding NAs) present for each
#       subject stratified by folder or time points.
#       This script is enhanced to also update the 'data_dictionary_elements_EDIT_ME.csv'
#       with 'Total_Non_Missing_Count' and 'Folders_Recorded_In' for each data element.
#       -- for NERO Trial


# --- R Code (Base R): Subject-Folder Data Field Count ---
# Objective: Calculate the number of non-missing data fields for each subject
# at each folder (time point), and visualize this as a heatmap.
# This script also updates the 'data_dictionary_elements_EDIT_ME.csv' with
# 'Total_Non_Missing_Count' and 'Folders_Recorded_In' for each data element.

# --- 0. Sourcing external configuration and logger script ---
# The config.R file provides the paths and logger function.
source("config.R")

# Initialize the logger object using the functions from config.R.
# The paths for the report and log file are defined in config.R.
logger <- create_logger(file.path(output_dir_path, html_report_name), file.path(output_dir_path, log_file_name))
logger$report_header("Processing Subject-Folder Data Field Counts")
logger$report_paragraph("This script calculates the number of non-missing data points for each subject, stratified by RAVE folder (visit). It produces a heatmap visualization and updates the data dictionary with new summary statistics.")

# Ensure the output directory exists
if (!dir.exists(output_dir_path)) {
  dir.create(output_dir_path, recursive = TRUE)
}
logger$log(sprintf("Output directory is: %s", output_dir_path), level = "INFO")

# Get a list of all CSV files from the correct input directory as defined in config.R
# (case-insensitive) match for csv or CSV
rave_csv_files <- list.files(rave_data_dir_path, pattern = "\\.csv$|\\.CSV$", full.names = TRUE)

# --- Load the manually edited folder chronological sequence ---
# IMPORTANT: This file should be in the output directory
path_manual_sequence_csv <- file.path(output_dir_path, "folders_to_sequence_MANUAL_EDIT.csv")

logger$report_header("Folder Sequence and Matrix Construction")
if (!file.exists(path_manual_sequence_csv)) {
  logger$log(sprintf("Manual folder sequence file not found at %s. Aborting.", path_manual_sequence_csv), level = "ERROR")
  stop(sprintf("ERROR: Manual folder sequence file not found at %s.\nPlease ensure you have run Part 1 of the Subject-Folder script, manually edited the CSV file with sequences, and saved it.", path_manual_sequence_csv))
}
df_folder_sequence <- read.csv(path_manual_sequence_csv, stringsAsFactors = FALSE)

# Basic validation for the sequence file
if (!"Folder_Name" %in% colnames(df_folder_sequence) || !"Sequence" %in% colnames(df_folder_sequence)) {
  logger$log("Manual folder sequence CSV must contain 'Folder_Name' and 'Sequence' columns. Aborting.", level = "ERROR")
  stop("ERROR: Manual folder sequence CSV must contain 'Folder_Name' and 'Sequence' columns.")
}
if (any(is.na(df_folder_sequence$Sequence))) {
  logger$log(" 'Sequence' column in manual folder sequence CSV contains missing values. Please fill all entries. Aborting.", level = "ERROR")
  stop("ERROR: 'Sequence' column in manual folder sequence CSV contains missing values. Please fill all entries.")
}
if (any(duplicated(df_folder_sequence$Sequence))) {
  logger$log("Duplicate sequence numbers found in your folder sequence CSV. This might indicate an error in ordering.", level = "WARNING")
}
if (any(duplicated(df_folder_sequence$Folder_Name))) {
  logger$log("Duplicate folder names found in your folder sequence CSV. Please ensure each folder name is unique.", level = "WARNING")
}

logger$report_table(df_folder_sequence[order(df_folder_sequence$Sequence), ], caption = "Folder sequence order")


# --- Load Data Dictionary Components ---
# These files are generated and saved to the output directory
path_forms_dict_csv <- file.path(output_dir_path, "data_dictionary_forms_EDIT_ME.csv")
path_elements_dict_csv <- file.path(output_dir_path, "data_dictionary_elements_EDIT_ME.csv")

if (!file.exists(path_forms_dict_csv)) {
  logger$log(sprintf("Forms data dictionary not found at %s. Please run the Data Dictionary Creation script and ensure it's saved.", path_forms_dict_csv), level = "ERROR")
  stop(sprintf("ERROR: Forms data dictionary not found at %s. Please run the Data Dictionary Creation script and ensure it's saved.", path_forms_dict_csv))
}
if (!file.exists(path_elements_dict_csv)) {
  logger$log(sprintf("Elements data dictionary not found at %s. Please run the Data Dictionary Creation script and ensure it's saved.", path_elements_dict_csv), level = "ERROR")
  stop(sprintf("ERROR: Elements data dictionary not found at %s. Please run the Data Dictionary Creation script and ensure it's saved.", path_elements_dict_csv))
}

df_forms_dict <- read.csv(path_forms_dict_csv, stringsAsFactors = FALSE)
df_elements_dict <- read.csv(path_elements_dict_csv, stringsAsFactors = FALSE)

logger$report_paragraph("Initial data dictionary elements:")
logger$report_table(head(df_elements_dict), caption = "First 6 rows of Data Elements dictionary (initial state)")


# --- Initialize or Reset new columns in df_elements_dict for this script's processing ---
# These columns will be populated by this script based on scanning RAVE data.
df_elements_dict$Total_Non_Missing_Count <- 0 # Reset for fresh count
df_elements_dict$Folders_Recorded_In <- "" # Reset for fresh list


# --- 1. Extract Subject-Folder-NonMissingFieldCounts from All Forms ---
# Initialize an empty list to store data frames of counts for Subject-Folder aggregation
all_subject_folder_counts <- list()
k <- 1 # Counter for list elements for all_subject_folder_counts

# Temporary data structure to hold counts and unique folders per data element
# This will be used to update df_elements_dict later
element_stats_temp <- list()

logger$report_paragraph("Scanning RAVE CSVs to count non-missing data fields and record folder presence per Data Element...")
if (length(rave_csv_files) == 0) {
  logger$log(sprintf("No CSV files found in the specified RAVE data directory: %s. Cannot populate counts/folders in dictionary.", rave_data_dir_path), level = "WARNING")
} else {
  for (file_path in rave_csv_files) {
    file_basename <- basename(file_path)
    
    # Get the RAVE_Form_Name from the forms dictionary using case-insensitive match
    rave_form_name_from_forms_dict <- df_forms_dict$RAVE_Form_Name[tolower(df_forms_dict$RAVE_CSV_File_Name) == tolower(sub("\\.csv$", "", file_basename, ignore.case = TRUE))]
    
    if (length(rave_form_name_from_forms_dict) == 0) {
      logger$log(sprintf("'%s' not mapped in forms dictionary. Skipping for data element counts.", file_basename), level = "INFO")
      next # Skip if the CSV is not listed in the dictionary
    } else if (length(rave_form_name_from_forms_dict) > 1) {
      logger$log(sprintf("Multiple RAVE_Form_Names found for '%s' in forms dictionary. Using the first one.", file_basename), level = "WARNING")
      rave_form_name_from_forms_dict <- rave_form_name_from_forms_dict[1]
    }
    
    df_form <- tryCatch({
      read.csv(file_path, stringsAsFactors = FALSE)
    }, error = function(e) {
      logger$log(sprintf("Could not read %s. Skipping. Error: %s", file_basename, e$message), level = "WARNING")
      return(NULL)
    })
    
    if (is.null(df_form)) {
      next # Skip to next file if reading failed
    }
    
    # Check for 'Subject' and 'Folder' columns (needed for subject-folder counts)
    has_subject_col <- "Subject" %in% colnames(df_form)
    has_folder_col <- "Folder" %in% colnames(df_form)
    
    # Rename 'Subject' to 'Subject_ID' for consistency if present
    if (has_subject_col) {
      names(df_form)[names(df_form) == "Subject"] <- "Subject_ID"
      df_form$Subject_ID <- trimws(df_form$Subject_ID)
    }
    
    # Handle NA values in Folder column by replacing with 'cross-sectional' if present
    if (has_folder_col) {
      df_form$Folder <- trimws(df_form$Folder)
      if (any(is.na(df_form$Folder))) {
        df_form$Folder[is.na(df_form$Folder)] <- "cross-sectional"
      }
    }
    
    
    # --- Filter columns to count based on the data dictionary for the current form ---
    # Get relevant data element names for this specific RAVE form from the elements dictionary.
    # Convert both sides to lowercase for case-insensitive comparison.
    relevant_elements_for_form_df <- df_elements_dict[
      tolower(df_elements_dict$RAVE_Form_Name) == tolower(sub("\\.csv$", "", file_basename, ignore.case = TRUE)),
      c("Data_Element_Name"),
      drop = FALSE # Keep as a data frame even if only one column is selected
    ]
    
    if (nrow(relevant_elements_for_form_df) == 0) {
      logger$log(sprintf("No data elements defined for form '%s' in elements dictionary. Skipping for detailed counts.", rave_form_name_from_forms_dict), level = "INFO")
      next
    }
    
    # Identify columns in the current form that are actually data elements we care about
    cols_to_count_in_form <- intersect(colnames(df_form), relevant_elements_for_form_df$Data_Element_Name)
    
    if (length(cols_to_count_in_form) == 0) {
      logger$log(sprintf("No matching data element columns found in %s for form %s. Skipping for detailed counts.", file_basename, rave_form_name_from_forms_dict), level = "INFO")
      next
    }
    
    # --- NEW: Convert empty strings/whitespace-only strings to NA for relevant columns ---
    for (col_name in cols_to_count_in_form) {
      if (is.character(df_form[[col_name]])) { # Only apply to character columns
        df_form[[col_name]][trimws(df_form[[col_name]]) == ""] <- NA
      }
    }
    
    # --- Process for df_aggregated_counts (Subject-Folder-NonMissingFieldCounts) ---
    if (has_subject_col && has_folder_col) {
      # Sum non-missing values per row for the *selected* columns
      non_missing_counts_per_row <- rowSums(!is.na(df_form[, cols_to_count_in_form, drop=FALSE]))
      
      # Create a temporary data frame with Subject_ID, Folder, and the counts
      current_counts_df <- data.frame(
        Subject_ID = df_form$Subject_ID,
        Folder = df_form$Folder,
        Non_Missing_Fields = non_missing_counts_per_row,
        stringsAsFactors = FALSE
      )
      
      # Store this data frame for later aggregation
      all_subject_folder_counts[[k]] <- current_counts_df
      k <- k + 1
    } else {
      logger$log(sprintf("Skipping Subject-Folder aggregation for %s as it lacks 'Subject' or 'Folder' column.", file_basename), level = "INFO")
    }
    
    # --- Process for updating df_elements_dict (Total_Non_Missing_Count, Folders_Recorded_In) ---
    for (col_name in cols_to_count_in_form) {
      # Count non-missing values for this specific column across the whole form
      non_missing_col_count <- sum(!is.na(df_form[[col_name]]))
      
      # Get unique folders where this data element has non-missing data
      folders_with_data_for_col <- character(0)
      if (has_folder_col) {
        folders_with_data_for_col <- unique(df_form$Folder[!is.na(df_form[[col_name]])])
      } else {
        # If no Folder column, and data exists, consider it 'cross-sectional' for this element's presence
        if (non_missing_col_count > 0) {
          folders_with_data_for_col <- "cross-sectional"
        }
      }
      
      # Ensure folders_with_data_for_col is a character vector for pasting
      if (length(folders_with_data_for_col) == 0) {
        folders_str_for_col <- ""
      } else {
        folders_str_for_col <- paste(sort(folders_with_data_for_col), collapse = "; ") # Sort for consistency
      }
      
      # Aggregate counts and folders for each Data_Element_Name in the temporary list
      if (col_name %in% names(element_stats_temp)) {
        element_stats_temp[[col_name]]$count <- element_stats_temp[[col_name]]$count + non_missing_col_count
        # Add new unique folders
        existing_folders <- unlist(strsplit(element_stats_temp[[col_name]]$folders, "; "))
        updated_folders <- unique(c(existing_folders, folders_with_data_for_col))
        element_stats_temp[[col_name]]$folders <- paste(sort(updated_folders), collapse = "; ")
      } else {
        element_stats_temp[[col_name]] <- list(
          count = non_missing_col_count,
          folders = folders_str_for_col
        )
      }
    }
  }
}

# --- Update df_elements_dict with aggregated counts and folders from element_stats_temp ---
# If a Data_Element_Name appears in multiple RAVE forms, the 'Total_Non_Missing_Count'
# will represent the sum of non-missing values for that element across ALL forms it was found in.
# Similarly, 'Folders_Recorded_In' will list all unique folders where that element had data,
# aggregated across all forms. This provides a global view of data element usage and completeness.
for (i in 1:nrow(df_elements_dict)) {
  element_name <- df_elements_dict$Data_Element_Name[i]
  if (element_name %in% names(element_stats_temp)) {
    df_elements_dict$Total_Non_Missing_Count[i] <- element_stats_temp[[element_name]]$count
    df_elements_dict$Folders_Recorded_In[i] <- element_stats_temp[[element_name]]$folders
  }
}


# --- Aggregate Subject-Folder Counts (from all_subject_folder_counts) ---
if (length(all_subject_folder_counts) == 0) {
  logger$log("No Subject-Folder pairs could be aggregated. Skipping heatmap and bar plots related to subject-folder counts.", level = "WARNING")
  df_aggregated_counts <- data.frame(Subject_ID = character(0), Folder = character(0), Non_Missing_Fields = numeric(0))
} else {
  df_combined_counts <- do.call(rbind, all_subject_folder_counts)
  # Aggregate counts by Subject_ID and Folder
  # IMPORTANT NOTE: The 'Non_Missing_Fields' count here represents the SUM of non-missing fields
  # across ALL records (rows) that share the same Subject_ID and Folder.
  # This means if a subject has multiple records for a given folder (e.g., from repeating groups
  # like multiple adverse events, or from different forms collected at the same folder),
  # their total count for that Subject_ID-Folder cell will be the sum of non-missing fields
  # from all those individual records. Thus, this count can exceed the total number of
  # unique data elements defined in the dictionary.
  df_aggregated_counts <- aggregate(Non_Missing_Fields ~ Subject_ID + Folder,
                                    data = df_combined_counts,
                                    FUN = sum)
  logger$log(sprintf("Total unique Subject_ID-Folder combinations with data: %d", nrow(df_aggregated_counts)), level = "INFO")
  logger$report_table(head(df_aggregated_counts, 10), caption = "First 10 aggregated Subject-Folder counts")
}


# --- 2. Construct the Subject-by-Folder Field Count Matrix ---
if (nrow(df_aggregated_counts) > 0) {
  unique_subjects <- unique(df_aggregated_counts$Subject_ID)
  
  # Order folders based on the provided sequence from the manual CSV
  ordered_folders_in_data <- intersect(df_folder_sequence$Folder_Name[order(df_folder_sequence$Sequence)], unique(df_aggregated_counts$Folder))
  
  # Identify and add any folders that are in the data but NOT in the sequence file
  folders_not_sequenced <- setdiff(unique(df_aggregated_counts$Folder), ordered_folders_in_data)
  if (length(folders_not_sequenced) > 0) {
    logger$log(sprintf("The following folders are present in your data but NOT in the provided sequence file: %s. They will appear at the end of the matrix/heatmap in alphabetical order.", paste(sort(folders_not_sequenced), collapse = ", ")), level = "WARNING")
    # Add these unsequenced folders to the end, sorted alphabetically
    ordered_folders_in_data <- c(ordered_folders_in_data, sort(folders_not_sequenced))
  }
  
  # Initialize an empty matrix with 0 values for counts
  subject_folder_count_matrix <- matrix(
    0, # Initialize with 0 counts
    nrow = length(unique_subjects),
    ncol = length(ordered_folders_in_data),
    dimnames = list(unique_subjects, ordered_folders_in_data)
  )
  
  # Populate the matrix with non-missing field counts
  for (row_idx in 1:nrow(df_aggregated_counts)) {
    subject <- df_aggregated_counts[row_idx, "Subject_ID"]
    folder <- df_aggregated_counts[row_idx, "Folder"]
    count <- df_aggregated_counts[row_idx, "Non_Missing_Fields"]
    
    if (subject %in% unique_subjects && folder %in% ordered_folders_in_data) {
      subject_folder_count_matrix[subject, folder] <- count
    }
  }
  
  logger$log("Head of Subject-by-Folder Non-Missing Field Count Matrix:", level = "INFO")
  logger$report_table(head(subject_folder_count_matrix[, 1:min(ncol(subject_folder_count_matrix), 5)]), caption = "First 5 columns of non-missing field count matrix")
  
  
  # --- Save the count matrix as a CSV ---
  output_count_matrix_csv <- file.path(output_dir_path, "subject_folder_field_counts_matrix.csv")
  write.csv(subject_folder_count_matrix, output_count_matrix_csv, row.names = TRUE) # Keep row names for Subject_IDs
  logger$report_paragraph(sprintf("Subject-by-Folder Field Count Matrix saved to: <br> %s", basename(output_count_matrix_csv)))
} else {
  logger$log("No aggregated subject-folder counts available. Skipping matrix creation and heatmap.", level = "INFO")
  subject_folder_count_matrix <- NULL # Ensure it's NULL if no data
}


# --- 3. Visualize as a Heatmap ---
logger$report_header("Heatmap Visualization")
if (!is.null(subject_folder_count_matrix) && nrow(subject_folder_count_matrix) > 0 && ncol(subject_folder_count_matrix) > 0) {
  # Load master subjects for heatmap ordering (rows) from the output directory
  path_master_subjects_rds <- file.path(output_dir_path, master_subjects_filename)
  df_master_subjects <- NULL
  if (file.exists(path_master_subjects_rds)) {
    df_master_subjects <- readRDS(path_master_subjects_rds)
  } else {
    logger$log(sprintf("Master subject list not found at %s. Heatmap rows will not be ordered by final status.", path_master_subjects_rds), level = "WARNING")
  }
  
  plot_matrix_counts <- subject_folder_count_matrix # Start with the chronologically ordered count matrix
  if (!is.null(df_master_subjects) && "Final_Subject_Status" %in% colnames(df_master_subjects)) {
    # Create an ordered list of subjects based on their status
    ordered_subjects_by_status <- df_master_subjects[order(df_master_subjects$Final_Subject_Status, df_master_subjects$Subject_ID), "Subject_ID"]
    
    # Filter and reorder the matrix rows based on this ordered list
    subjects_in_matrix <- rownames(plot_matrix_counts)
    ordered_subjects_for_plot <- intersect(ordered_subjects_by_status, subjects_in_matrix)
    
    # Reorder rows of the matrix for plotting
    plot_matrix_counts <- plot_matrix_counts[ordered_subjects_for_plot, , drop = FALSE]
  } else {
    # Default to alphabetical order if no status to sort by
    plot_matrix_counts <- plot_matrix_counts[order(rownames(plot_matrix_counts)), ]
  }
  
  
  # --- Heatmap Plot ---
  png_width <- 1200 # Default width, adjust as needed
  png_height <- max(800, nrow(plot_matrix_counts) * 10) # Adjust height based on number of subjects
  png_height <- min(png_height, 1500) # Cap max height
  png_res <- 100 # Resolution
  
  output_heatmap_counts_png <- file.path(output_dir_path, "subject_folder_field_counts_heatmap.png")
  png(output_heatmap_counts_png, width = png_width, height = png_height, res = png_res) 
  par(mar = c(10, 8, 4, 2) + 0.1) # Set margins for the plot
  
  color_palette <- colorRampPalette(c("white", "lightblue", 'blue', "darkblue"))(10) # Example color ramp
  
  heatmap(
    log(plot_matrix_counts+1), # Using log(value+1) for better visualization of skewed counts
    Rowv = NA,           # Do not reorder rows (they are pre-ordered by status)
    Colv = NA,           # Do not reorder columns (they are pre-ordered chronologically)
    col = color_palette, # Use a color ramp for counts
    labCol = colnames(plot_matrix_counts), # Show folder names on x-axis
    labRow = rownames(plot_matrix_counts), # Show subject IDs on y-axis
    main = "Subject-Folder Non-Missing Field Counts Heatmap",
    xlab = "RAVE Folder (Chronological Visit)",
    ylab = "Subject ID (Ordered by Final Status)",
    cexCol = 0.7, # Adjust font size for column labels
    cexRow = 0.7, # Adjust font size for row labels,
    scale='none',
    margins = c(7, 7) # Adjust column label margin if too many folders
  )
  dev.off()
  logger$report_image(output_heatmap_counts_png, caption = "Subject-Folder Non-Missing Field Counts Heatmap")
  
  ###### updated on 16/10/2025, adding a section to
  ## create another heatmap where subjects are clustered based on the
  ## pattern of the data field counts
  hcSubjects <- hclust(dist((plot_matrix_counts)))
  
  output_heatmap_counts_png2 <- file.path(output_dir_path, "subject_folder_field_counts_heatmap_clustered.png")
  png(output_heatmap_counts_png2, width = png_width, height = png_height, res = png_res) 
  par(mar = c(10, 8, 4, 2) + 0.1) # Set margins for the plot
  
  heatmap(
    log(plot_matrix_counts+1)[hcSubjects$order, ], # Using log(value+1) for better visualization of skewed counts
    Rowv = NA,           # Do not reorder rows (they are pre-ordered by hierarchical clustering)
    Colv = NA,           # Do not reorder columns (they are pre-ordered chronologically)
    col = color_palette, # Use a color ramp for counts
    labCol = colnames(plot_matrix_counts), # Show folder names on x-axis
    labRow = rownames(plot_matrix_counts)[hcSubjects$order], # Show subject IDs on y-axis
    main = "Subject-Folder Non-Missing Field Counts Heatmap",
    xlab = "RAVE Folder (Chronological Visit)",
    ylab = "Subject ID (Ordered by Clustering)",
    cexCol = 0.7, # Adjust font size for column labels
    cexRow = 0.7, # Adjust font size for row labels
    scale='none',
    margins = c(7, 7) # Adjust column label margin if too many folders
  )
  
  dev.off()
  logger$report_image(output_heatmap_counts_png2, caption = "Clustered Subject-Folder Non-Missing Field Counts Heatmap")
  
} else {
  logger$log("Not enough data to generate heatmap for subject-folder field counts.", level = "INFO")
}


# --- 4. High-Level Summaries and Bar Plots ---
logger$report_header("High-Level Data Point Summaries")

if (nrow(df_aggregated_counts) > 0) {
  total_data_points <- sum(df_aggregated_counts$Non_Missing_Fields)
  logger$report_paragraph(sprintf("Total number of non-missing data points across all subjects and folders: <b>%d</b>", total_data_points))
  
  
  # 4.1. Summary by Subject
  subject_total_counts <- aggregate(Non_Missing_Fields ~ Subject_ID,
                                    data = df_aggregated_counts,
                                    FUN = sum)
  subject_total_counts <- subject_total_counts[order(subject_total_counts$Non_Missing_Fields, decreasing = TRUE), ]
  
  logger$report_paragraph("Top 10 Subjects by Total Non-Missing Data Points:")
  logger$report_table(head(subject_total_counts, 10), caption = "Top 10 Subjects by Total Non-Missing Data Points")
  
  # Bar plot by Subject
  output_barplot_subject_png <- file.path(output_dir_path, "total_data_points_by_subject_barplot.png")
  png(output_barplot_subject_png, width = 1000, height = 800, res = 100)
  par(mar = c(12, 6, 4, 2) + 0.1) # Adjust margins: bottom, left, top, right
  barplot_subject_colors <- rainbow(nrow(subject_total_counts)) # Use a color palette
  
  barplot(
    height = subject_total_counts$Non_Missing_Fields,
    names.arg = subject_total_counts$Subject_ID,
    main = paste0("Total Non-Missing Data Points by Subject (Total: ", total_data_points, ")"),
    xlab = NA,
    ylab = "Number of Data Points",
    col = barplot_subject_colors,
    las = 2, # Rotate x-axis labels vertically
    cex.names = 0.7, # Adjust font size for x-axis labels
    cex.axis = 0.8,
    border = NA # No borders on bars
  )
  # Add total label to the plot
  mtext(paste0("Total Data Points: ", total_data_points), side = 3, line = -1.5, cex = 1.2)
  
  #Add x-axis title that does not overlap with the Subject IDs 
  mtext('Subject ID', 1,6)
  
  dev.off()
  logger$report_image(output_barplot_subject_png, caption = "Total Non-Missing Data Points by Subject")
  
  
  # 4.2. Summary by Folder (Chronological Order)
  folder_total_counts <- aggregate(Non_Missing_Fields ~ Folder,
                                   data = df_aggregated_counts,
                                   FUN = sum)
  
  # Merge with sequence to order chronologically
  folder_total_counts_ordered <- merge(
    folder_total_counts,
    df_folder_sequence[, c("Folder_Name", "Sequence")],
    by.x = "Folder",
    by.y = "Folder_Name",
    all.x = TRUE # Keep folders not in sequence, they will have NA for Sequence
  )
  
  # Handle folders not in sequence: assign them a very high sequence number to appear last
  folder_total_counts_ordered$Sequence[is.na(folder_total_counts_ordered$Sequence)] <- max(df_folder_sequence$Sequence, na.rm = TRUE) + 1 # Place at the end
  
  folder_total_counts_ordered <- folder_total_counts_ordered[order(folder_total_counts_ordered$Sequence), ]
  
  logger$report_paragraph("Data Points by Folder (Chronological Order):")
  logger$report_table(folder_total_counts_ordered[, c("Folder", "Non_Missing_Fields")], caption = "Data Points by Folder")
  
  # Bar plot by Folder
  output_barplot_folder_png <- file.path(output_dir_path, "total_data_points_by_folder_barplot.png")
  png(output_barplot_folder_png, width = 1000, height = 800, res = 100)
  par(mar = c(12, 6, 4, 2) + 0.1) # Adjust margins
  barplot_folder_colors <- terrain.colors(nrow(folder_total_counts_ordered)) # Another color palette
  
  barplot(
    height = folder_total_counts_ordered$Non_Missing_Fields,
    names.arg = folder_total_counts_ordered$Folder,
    main = paste0("Total Non-Missing Data Points by Folder (Total: ", total_data_points, ")"),
    xlab = NA,
    ylab = "Number of Data Points",
    col = barplot_folder_colors,
    las = 2, # Rotate x-axis labels vertically
    cex.names = 0.8, # Adjust font size for x-axis labels
    cex.axis = 0.8,
    border = NA # No borders on bars
  )
  # Add total label to the plot
  mtext(paste0("Total Data Points: ", total_data_points), side = 3, line = -1.5, cex = 1.2)
  
  #Add x-axis title that does not overlap with the x-axis values 
  mtext('RAVE Folder (Chronological Order)', 1,6)
  
  dev.off()
  logger$report_image(output_barplot_folder_png, caption = "Total Non-Missing Data Points by Folder")
} else {
  logger$log("No aggregated data counts available for bar plots.", level = "INFO")
}


# --- Final Save of the Updated Data Elements Dictionary ---
# This saves df_elements_dict with the new 'Total_Non_Missing_Count' and 'Folders_Recorded_In' columns.
output_elements_dict_csv_path <- file.path(output_dir_path, "data_dictionary_elements_EDIT_ME.csv")
write.csv(df_elements_dict, output_elements_dict_csv_path, row.names = FALSE)
logger$report_paragraph(sprintf("Updated Data Elements dictionary saved to: <br> %s. Please review this file for new count and folder information.", basename(output_elements_dict_csv_path)))


# --- Finalize Logger ---
logger$finalize()
#logger$close()
