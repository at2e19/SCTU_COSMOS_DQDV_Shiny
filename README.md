# COSMOS: **a FAIR-aligned infrastructure for clinical trial data validation, warehousing and interactive analysis**

Manuscript under revision following peer review at *Bioinformatics Advances*.  
Previous paper in this series published in *Society for Clinical Trials*: [View publication](https://doi.org/10.1177/17407745241304331)  
Repository for the previous paper: [View GitHub repository](https://github.com/uhkniazi/SCTU_SQLDB_Supplementary)

## Introduction

The below material will act as a working practice document for the use of the Data Quality and Data Validation (DQ&DV) pipeline as well as the Shiny Applications that work in tandem with the Clinical Omics System for Metadata and Outcome Storage (COSMOS) database.

This added functionality to the COSMOS ecosystem allows the infrastructure to bridge database management, data validation and visualisation to aid in scientific discovery and translational research. A further explanation of the database structure can be found in the previous paper's [GitHub repository](https://github.com/uhkniazi/SCTU_SQLDB_Supplementary).

All code has been developed and tested with R 4.6.1 and Bioconductor 3.23 on macOS 26.7.3 (Apple Silicon) using MySQL Community Server 26.10.0. Package dependencies have been listed further down in this document, with required versions specified in the code snippet.

## Pre-Requisites

### Downloading and Installing R and RStudio

All Shiny apps require the user to have R and Rstudio downloaded and installed. 

To download the R programming language, visit [The Comprehensive R Archive Network](https://cran.r-project.org/) and download and install the latest distribution for your operating system.

![](images/clipboard-1583914630.png)

For example, Windows users should select Download R for Windows, followed by base, as shown below:

![](images/clipboard-950191346.png)

Finally, select Download R-4.5 for Windows, or whichever version is displayed as the most recent distribution.

![](images/clipboard-2013243176.png)

To run the R shiny applications, download RStudio. RStudio Desktop can be downloaded for free from [here](https://posit.co/downloads/).

To install RStudio, follow the instructions on the website and select ‘Download RStudio’.

![](images/clipboard-589379295.png)

On the following page, download the RStudio Desktop installer appropriate for your operating system.

![](images/clipboard-3443378578.png)

Once installed, RStudio can be opened like any other application on your computer.

### Downloading MySQL and Setting Up the Empty Database

The repository also contains a script to set up a test MySQL database, as well as demo data for demonstration purposes.

For this, MySQL Server (where the database runs) and MySQL Workbench (the graphical tool used to interact with the server) should be setup.

Download MySQL from the [official MySQL downloads page](https://dev.mysql.com/downloads/).

  
![](images/Screenshot%202026-12-10%20at%2015.19.20.png)

Run the installer and select **MySQL Server** for installation. Once installation is complete, follow the MySQL Configurator steps to configure the server.


![](images/Screenshot%202026-12-10%20at%2015.30.20.png)

During configuration:

1. Configure MySQL Server as a local server instance.
2. Keep the default MySQL port unless another port is required on your system.
3. Set and securely record the password for the MySQL `root` account.
4. Complete the configuration and confirm that the MySQL service starts successfully.

The database can subsequently be accessed and managed through MySQL Workbench.

To download MySQL Workbench, the official graphical user interface tool for MySQL, visit [this link](https://dev.mysql.com/downloads/workbench/) and download the latest release for your operating system.

![](images/clipboard-347655468.png)

Once downloaded, you will need to set up a new connection. This can be done by pressing the ‘+’ as below and filling out the necessary details (such as naming your connection). For any problems with this process, along with a deeper walk through of the MySQL Workbench interface, it is advisable to check the User Manual [here](#0)

![](images/clipboard-2469758541.png)

Once you have this connection set up, you can use the ‘`create_database_demo_GSE37250.sql`’ file to populate the database. This already contains publicly available data that will be used for the Shiny tutorials further down in this readme. You first will need to click the icon for ‘open’ in MySQL Workbench (this is the second icon from the left) and navigate to the sql file you want to open.

A blank schema file has also been provided (`create_database_demo.sql)` should you wish to use this instead for your own work.

![](images/clipboard-3584927869.png)

If you now execute the open script (shift+control/cmd+enter), you will create the database called ‘cosmos_paper_demo’.

![](images/clipboard-3187760056.png)

If you have done everything correctly, you will now see the database in your schema tab on the left hand side, with the appropriate tables populated (depending on the schema used).

![](images/clipboard-1881489504.png)

### Required Packages

Before we are able to run the DQ&DV pipeline or either of the included RShiny modules, we need to ensure we have all necessary packages required on our system. You can run the below block of code to install all required dependencies.

```         
# List of required packages
required_packages <- c("DBI"          = "1.4.0",
                       "RMySQL"       = "0.11.3",
                       "odbc"         = "1.7.2",
                       "shiny"        = "1.16.0",
                       "DT"           = "0.34.0",
                       "shinyWidgets" = "0.9.1",
                       "plotly"       = "4.12.1",
                       "rstudioapi"   = "0.19.0",
                       "base64enc"    = "0.1-6",
                       "downloader"   = "0.4.1",
                       "MASS"         = "7.3-66")

# Install missing packages
missing_packages <- required_packages[!(required_packages %in% installed.packages()[,"Package"])]

if(length(missing_packages)) {
  install.packages(missing_packages, dependencies = TRUE)
}

# Load Bioconductor packages separately
if (!requireNamespace("BiocManager", quietly = TRUE)) {
  install.packages("BiocManager")
}

bioconductor_packages <- c("Biobase"      = "2.72.0",
                           "BiocGenerics" = "0.58.1",
                           "limma"        = "3.68.5")
for (pkg in bioconductor_packages) {
  if (!pkg %in% installed.packages()[,"Package"]) {
    BiocManager::install(pkg, version = "3.23", update = FALSE, ask = FALSE)
  }
}

# Load all required packages
invisible(lapply(required_packages, function(pkg) suppressPackageStartupMessages(library(pkg, character.only = TRUE))))
```

## Data Quality and Data Validation (DQ&DV)

The below provides a comprehensive, high-level overview of the COSMOS automated data pipeline. It details the complete process, from the initial **discovery and quality assessment** of raw data to its final ingestion and subsequent quality control checks. While the current pipeline is specifically configured for **RAVE data dumps from clinical studies**, its modular design means it can be readily adapted to handle other machine-readable sources. The pipeline is designed to be a repeatable and robust system for moving data from a source (data lake) to a destination (data warehouse).

The demo data in the `Dummy` folder (which `config.R` points to) is a synthetic, RAVE-style export of a fictional three-site trial: 60 subjects, seven eCRF forms and six visits. Fifty known data errors have been deliberately injected so you can see what each script detects. See [Synthetic validation dataset with known errors](#synthetic-validation-dataset-with-known-errors) for details.

## **Phase 1: Foundational Setup & Automated Data Discovery**

This initial phase sets up the environment and automatically discovers and documents the raw data. It establishes the core references and lists that the rest of the pipeline relies on.

-   **config.R & 00_cosmosDB_utilities.R**: These foundational scripts provide the necessary configuration settings and a library of reusable functions. They handle tasks such as establishing database connections and are sourced by almost every other script in the pipeline.

### **Detailed Logic: Master Subject List Creation & Validation (01_subjects_master_list.R)**

This crucial script processes raw data from four key RAVE form CSV files to create a definitive, validated master list of all subjects.

**Input Data Sources:**

-   Primary Record (default.csv): Contains foundational subject information, including the unique Subject_ID.

-   Eligibility (ie_2.csv): Provides details on a subject's eligibility status.

-   Randomisation (rd.csv): (If applicable) Contains randomization date and treatment arm.

-   End of Study (eos.csv): Captures the final status and reason for a subject's completion or withdrawal.

Deriving Final_Subject_Status:

A single, definitive status is assigned to each subject using the following hierarchical logic:

1.  **Highest Priority: End of Study**: If a subject has a non-missing EOS_Reason, their status is set to Completed/Withdrawn.

2.  **Next Priority: Not Eligible**: If there is no EOS status, but the subject was found Not Eligible, their status is Screen Failed.

3.  **Next Priority: Randomized**: If neither of the above applies but the subject has a Randomisation_Date, their status is Randomized.

4.  **Lowest Priority: Consented**: If none of the higher statuses apply, they are considered Consented.

Automated Data Quality Checks:

The script performs critical checks to ensure data integrity. Warnings are issued for any issues found.

-   **Subject_ID Uniqueness**: A check is performed to identify any duplicate Subject_IDs. The script removes duplicates, ensuring the final master list contains only unique subjects.

-   **Temporal Consistency Check 1**: It verifies that a subject's Randomisation_Date occurs after their Eligibility_Form_Date.

-   **Temporal Consistency Check 2**: It verifies that a subject's EOS_Form_Date occurs after their Randomisation_Date.

-   **Logical Consistency Check**: It identifies any subjects who are marked as "Screen Failed" but also have a Randomisation_Date, highlighting a contradiction.

Output:

After all derivations and validations, the refined master list (df_master_subjects) is saved in two formats:

-   .rds: R's native format, preserving all data types.

-   .csv: A widely compatible format for easy sharing.\
    A validation report or log is generated to summarize the quality of the derived list, serving as an audit trail for subsequent steps.

### **Detailed Logic: Automated Data Dictionary Creation (02_Data_Dictionary_from_ALS.R)**

This script is the first step in creating the metadata backbone for the entire pipeline. It takes manually exported data from the RAVE Annotated Listing Specification (ALS) file and turns it into structured, usable data dictionaries.

Purpose:

The primary purpose is to transform raw metadata from the ALS into two clean, standardized CSV files that serve as the definitive source of truth for understanding the RAVE data's structure and expected content.

Input Data Sources:

The script requires two input CSV files, which are manually exported from the ALS Excel file:

-   ALS_Forms_to_CSVs.csv: This file maps the formal RAVE form names (e.g., "Demographics") to the actual CSV filenames (e.g., "DM.csv") generated in the data dump.

-   ALS_Data_Elements.csv: This file provides detailed specifications for each data element, including its RAVE_Form_Name, Data_Element_Name, Data_Element_Type, Is_Mandatory status, and Allowed_Coded_Values.

Key Transformations:

The script performs a series of transformations on both input files:

-   **Standardized Naming**: It renames columns to ensure consistency and clarity (e.g., FormName becomes RAVE_Form_Name).

-   **Column Selection**: It drops irrelevant columns, keeping the data dictionaries lean and focused on what is essential for the pipeline.

-   **Critical Placeholder**: A **Critical** column is added to both output data frames, initialized with NA values. This is a crucial feature that allows for manual intervention, where a user can flag specific forms or data elements for prioritized quality control. This is a useful check for human review and is a point where discussion can be had with the end user and wider team to decide upon the critical data.

Output:

The script produces two primary output files, saved in a designated directory. The \_EDIT_ME suffix on both files is a deliberate and important signal that they require manual review and editing before being used by downstream processes.

-   data_dictionary_forms_EDIT_ME.csv: A map of RAVE forms to their corresponding CSV filenames.

-   data_dictionary_elements_EDIT_ME.csv: A comprehensive dictionary of all data elements.

> **Important:** this script overwrites its `_EDIT_ME` / `_MANUAL_EDIT` output each time it is run. Complete the manual edit before running any later scripts. Later scripts do not check that the edit has been done, and will either stop with an error or silently use the unedited file.

### **Detailed Logic: Subject-Folder Pair Extraction and Sequencing (03_subject_folder_pairs.R)**

This script scans all raw RAVE data to identify which subjects have data for which RAVE "Folders" (representing study visits or time points). Its core output is a list that enables the chronological ordering of all visits within the study.

Purpose:

The primary purpose is to:

-   Extract a complete list of every unique Subject-Folder pair present in the raw data.

-   Identify and categorize data from forms that do not have a time point.

-   Generate a file that requires manual input to define the correct chronological sequence of all study visits. This is another point for human intervention to add context to the folders or time points.

Input Data Sources:

The script's input is the full set of raw .csv and .CSV files from the RAVE data dump. It automatically scans the designated directory to find all relevant files.

Key Transformations:

The script processes the raw data as follows:

-   **Scan and Extract**: It iterates through every CSV file, extracting and consolidating the Subject and Folder columns.

-   **Handle Missing Time Points**: All rows where the Folder value is missing (NA) are recategorized and replaced with the string **"cross-sectional"**. This is a keyword also used within the COSMOS database clinical data table to identify data without a specific time point. This ensures that forms without a specific visit time point (e.g., demographics) are still accounted for and can be logically sequenced.

-   **Create Unique Pairs**: After consolidation, the script removes duplicate entries to produce a final data frame containing a single, unique record for every Subject-Folder pair present in the raw data.

Outputs & The Manual Step:

The script produces two key outputs:

-   subject_folder_presence_raw.rds: An R data object of the unique Subject-Folder pairs. This file is used as raw input for subsequent, fully automated steps.

-   folders_to_sequence_MANUAL_EDIT.csv: A critical, human-facing output. This CSV file lists all unique folder names found in the data, with an empty Sequence column. This is the essential manual step where the user, based on the study protocol, assigns a numerical sequence to each folder. The **\_MANUAL_EDIT** suffix is a clear signal that this file must be reviewed and edited by a human.

## **Phase 2: Pre-Ingestion Quality Checks & Visualizations**

This phase performs essential automated checks and creates visual aids to provide a high-level overview of the data and highlight potential issues in the raw data. The goal is to identify major data quality issues before a single record is ingested.

### **Detailed Logic: Subject-Folder Overlap Heatmap (04_subject_folder_overlap_heatmap.R)**

This script takes the extracted subject-folder data and, using a crucial manual input—the chronological ordering of the folders—creates a visual heatmap that instantly highlights patterns of data completeness and gaps.

Purpose:

The primary purpose is to:

-   Construct a structured matrix that shows which subjects have data for which folders.

-   Visualize this matrix as a heatmap to provide a rapid visual overview of data completeness.

-   Export a clean, ordered CSV of the same matrix for tabular analysis.

Input Data Sources:

This script requires three key files, two of which are outputs from previous steps:

1.  subject_folder_presence_raw.rds: The raw list of unique subject-folder pairs from the data lake, generated by the previous step.

2.  folders_to_sequence_MANUAL_EDIT.csv: The file containing the chronological Sequence numbers that were manually assigned by the user. This file provides the definitive order for the heatmap's columns.

3.  cosmos_master_subjects.rds: The master subject list, which includes the Final_Subject_Status, used to intelligently order the rows of the heatmap.

Key Transformations:

The script performs the following steps to construct the final heatmap:

-   **Load and Order**: It loads all three input files. It then orders the list of folders based on the Sequence column from the manually edited CSV.

-   **Handle Unsequenced Folders**: The script is designed to handle new folders that may have appeared in the raw data but were not included in the manual sequence file. It issues a warning and appends these unsequenced folders to the end of the chronological list alphabetically.

-   **Construct Matrix**: A matrix is built with subjects as rows and the chronologically ordered folders as columns. This is an incidence matrix. Each cell is populated with a 1 if a subject has data for that folder and 0 otherwise.

-   **Generate Heatmap Plot**: From this matrix, a heatmap visualization is generated. The rows (subjects) are strategically ordered by their **Final Subject Status** (e.g., all "Screen Failed" subjects together, all "Completed/Withdrawn" subjects together), making it easy to spot patterns related to subject outcome. The heatmap provides a quick, visual representation of data completeness across the study.

**Output:**

-   subject_folder_presence_matrix_ordered.csv: The 1/0 matrix is exported as a CSV, providing a simple, tabular summary of data completeness for further analysis.

-   subject_folder_folder_presence_heatmap.png: The final heatmap plot is saved as a PNG image file for easy viewing and sharing.

### **Detailed Logic: Subject-Folder Data Field Count (05_Subject_Folder_Data_Field_Count.R)**

This document provides a comprehensive explanation of the R script 05_Subject_Folder_Data_Field_Count.R. It outlines the script's objective, required inputs, detailed processing logic, and generated outputs.

1\. Script Objective

The primary objective of this R script is to:

-   **Quantify Data Completeness**: Calculate the number of non-missing data fields for each subject at each specific folder (time point) across all RAVE forms.

-   **Visualize Data Density**: Generate a heatmap to visually represent the data density (non-missing field counts) for subjects across different chronological folders.

-   **Summarize Data Points**: Provide high-level summaries and bar plots showing the total number of non-missing data points split by subjects and by folders.

-   **Enrich Data Dictionary**: Update the data_dictionary_elements_EDIT_ME.csv file by adding two new columns: Total_Non_Missing_Count (the total non-missing occurrences of each data element across the entire dataset) and Folders_Recorded_In (a list of unique folders where each data element has recorded data). This enrichment aids in identifying critical data elements.

2\. Inputs

This script relies on several input files, typically located in the output directory (output_dir) and RAVE data directory (rave_data_dir).

-   **RAVE Form .csv / .CSV Files (from Data Dump Directory)**: These are the raw data exports from the RAVE system, containing subject-specific data organized by forms (e.g., AE.csv, DM.csv). The script iterates through these files to extract and count data points.

-   **folders_to_sequence_MANUAL_EDIT.csv (Chronological Order)**: This file provides the desired chronological order for the study folders/visits. It's crucial for ordering the heatmap and folder-based bar plot.

-   **data_dictionary_forms_EDIT_ME.csv (Form-CSV Mapping)**: This data dictionary file maps RAVE form names to their corresponding CSV filenames, allowing the script to correctly identify which data elements belong to which form.

-   **data_dictionary_elements_EDIT_ME.csv (Initial Data Elements Metadata)**: This data dictionary file lists all defined data elements, their descriptions, types, and the RAVE forms they belong to. This script updates this file.

-   **cosmos_master_subjects.rds (for Heatmap Ordering)**: This R data object contains a consolidated list of all subjects and their final study status. It's used to order the rows of the heatmap for better interpretability (e.g., grouping subjects by their outcome).

3\. Core Processing & Aggregation

The script executes in several key stages:

-   3.1. Loading Inputs & Initializing df_elements_dict Columns\
    All necessary input CSVs and RDS files are loaded into R data frames. The df_elements_dict (the data elements dictionary) is initialized with two new columns: Total_Non_Missing_Count and Folders_Recorded_In, both set to initial values.

-   3.2. Looping Through Each RAVE CSV File\
    The script iterates through every RAVE CSV file found in the rave_data_dir. For each file:

-   **Form Identification**: It extracts the base filename (e.g., "AE.csv") and uses the data_dictionary_forms_EDIT_ME.csv to identify the corresponding RAVE Form Name (e.g., "Adverse Events").

-   **CSV Loading & Basic Checks**: The CSV file is loaded. Checks are performed to ensure Subject and Folder columns exist. The columns are renamed and cleaned for consistency.

-   **Identifying Relevant Data Elements**: Based on the form name, the script finds all relevant data elements from data_dictionary_elements_EDIT_ME.csv.

-   **Cleaning Empty Strings to NA**: Any cells containing only empty strings or whitespace are converted to NA, ensuring accurate counts of missing data.

-   **Calculating Non-Missing Field Counts per Row**: For each row, the script counts how many data fields have non-missing values.

-   **Accumulating Global Data Element Statistics**: For each Data_Element_Name, it sums its non-missing occurrences across all forms and collects all unique folders where it has recorded data. This provides a comprehensive view of the element's overall usage.

-   **Storing Subject-Folder Counts**: A temporary data frame is created with Subject_ID, Folder, and the Non_Missing_Fields count for each record, which is stored for later aggregation.

-   3.3. Updating Data Elements Dictionary (df_elements_dict)\
    After all RAVE CSV files have been processed, the global statistics are used to update the df_elements_dict. The Total_Non_Missing_Count and Folders_Recorded_In are populated for each data element, providing a holistic view of data element usage across the entire dataset.

-   3.4. Aggregating Subject-Folder Counts\
    All temporary data frames are combined and aggregated by Subject_ID and Folder, summing the Non_Missing_Fields for each unique combination. This count represents the total non-missing fields for a subject at a specific time point, measuring overall data density.

4\. Output Generation

The script generates several output files, typically saved in the output_dir.

-   subject_folder_field_counts_matrix.csv: A CSV file representing a matrix of non-missing data field counts.

-   subject_folder_field_counts_heatmap.png: A PNG image visualizing the count matrix as a heatmap.

-   total_data_points_by_subject_barplot.png: A PNG image displaying a bar plot of total non-missing data points for each subject.

-   total_data_points_by_folder_barplot.png: A PNG image displaying a bar plot of total non-missing data points for each folder.

-   data_dictionary_elements_EDIT_ME.csv (Updated): This is the original data dictionary elements file, now enriched with Total_Non_Missing_Count and Folders_Recorded_In columns.

### **Detailed Logic: Focused Data Quality Checks (06_Focused_Data_Quality_Checks.R)**

1\. Purpose and Scope

This script provides a comprehensive overview of the automated data quality (DQ) check process. It is designed to validate Medidata RAVE clinical trial data, which has been exported in a CSV format, against a pre-defined data dictionary. Its primary goal is to identify common data entry errors, inconsistencies, and potential issues within "critical" data elements. The script automates a series of validation rules to produce a detailed report of all issues and a high-level summary.

2\. Input Files

The script requires the following three input files to function correctly:

-   data_dictionary_forms_EDIT_ME.csv: This file serves a crucial role by providing the list of actual filenames for the RAVE export CSVs that the script needs to process.

-   data_dictionary_elements_EDIT_ME.csv: This is the core file that drives the validation process. It contains all the rules for each data element across all forms. This file also determines which forms are processed by including a "critical" flag for each element. The script will first read this file and identify all unique forms that have at least one element marked as critical. It will then proceed to process only those identified forms. The file also provides information such as:

-   Whether the field is mandatory.

-   The expected data type (Text, Numeric, Date, etc.).

-   The list of valid coded values (for categorical fields).

-   Any min/max range constraints for numeric or date fields.

**Data dictionary conventions required by this script**

-   `Is_Mandatory` must be `Y` or `TRUE`; any other value disables the mandatory-field check.
-   `Data_Element_Type` must be one of `Integer`, `Numeric`, `Decimal`, `DateTime`, `Text`, `DropDownList`, `RadioButton` or `Boolean`. Fields with other types (e.g. `String`) receive no type, range or coded-value checks.
-   `Allowed_Coded_Values` must be separated by `;` or `/`. Comma-separated lists are not checked.
-   `RAVE_Form_Name` must match the CSV file name without the extension (e.g. `vs` for `vs.csv`).
-   Do not mark free-text identifiers (e.g. `Subject`) as Critical, because every unique value would be flagged as an uncommon value.

-   **RAVE Export CSVs**: These are the actual data files exported from Medidata RAVE (e.g., AE.csv, DM.csv). The script expects these files to be located in a specific directory so it can load and validate them against the data dictionary rules.

3\. Data Quality Checks Performed

The script performs a series of checks, both on a row-by-row basis and as a whole-column analysis, to identify potential issues.

-   **Mandatory Field Check**: For every data element flagged as "mandatory," the script checks if any cells in that column are empty or contain NA values.

-   **Data Type Validation**: The script verifies that the data in each cell conforms to the expected data type defined in the data dictionary. For example, it will flag a character string in a field that is supposed to contain only numeric data.

-   **Out-of-Range Value Check**: For fields with numeric or date data, the script checks if the values fall within a predefined minimum and maximum range.

-   **Coded Value Validation**: For categorical fields (like DropDownList or RadioButton), the script compares each value against a master list of valid codes provided in the data dictionary.

-   **Statistical Outlier Detection**: For numeric fields, the script may perform a statistical check (such as using the Interquartile Range, or IQR) to identify extreme values that might be outliers.

-   **Uncommon Coded Values (Frequency Distribution Check)**: This check is a crucial component for finding potential typos. It is applied to fields with data types like DropDownList, Boolean, RadioButton, and any Text field that is not primarily numeric. The script generates a frequency table of all the values present in a column. It then identifies and flags values that appear an "uncommon" number of times—specifically, less than a defined threshold (e.g., appearing less than 3 times).

4\. Output Reports

After all checks are complete, the script generates two reports to provide a clear and organized summary of the findings.

-   DQ_Issues_Report_Critical_Elements.csv: The primary, detailed output report. One row per issue, giving the Subject, Form, Data Element, Folder, the value that triggered the flag and the Issue Type (e.g. "Missing Mandatory Data", "Invalid Coded Value"). A single value can generate more than one row if it fails more than one check.
-   A summary of issue counts by type, by data element and by subject is written to `process_log.txt` and `process_report.html`.

-   DQ_Summary_Report.txt: This is a high-level text file that provides an overview of the data quality run. It contains aggregated counts of all the different issue types that were found, the total number of issues identified, and the total number of forms that had at least one issue.

## **Phase 3: Automated Data Ingestion into the Data Warehouse**

With the foundational data prepared and checked, this phase populates the core tables of the COSMOS database. Before running these scripts, create the study record manually in MySQL Workbench, this instruction is also found at the top of script 08:

```sql
USE cosmos_paper_demo;
INSERT INTO `study` (`idStudy`, `StudyName`, `Disease`, `Treatment`)
VALUES (1, 'FAKE Trial', 'Oncology', 'Investigational Drug');
```

The `study_id` variable at the top of scripts 08–11 and 13 must match this `idStudy`. If the study does not exist, MySQL rejects the rows silently. Script 08 then reports a failed row count and later scripts stop with an error.

-   **08_Populate_Subject_Table.R**: This script takes the cleaned subject data and ingests it into the database's subject table. It establishes the foundational structure for all subsequent data.

-   **09_Populate_ClinicalData_VisitType.R**: This script populates the clinicaldata table with descriptive visit type data. It's designed with a deduplication check that allows it to be run multiple times safely. The reason this is important is because **Visit** and **Subject** identify a key unit of analysis in the database subjects table. The Visit numeric identifier in the Subjects table links to the text visit_type in the clinicaldata table. This is a keyword used in many workflows, so it is important to name it correctly as **"Visit_type"**. Note: A "Description" column is mandatory in the "folders_to_sequence_MANUAL_EDIT.csv" file.

-   **10_Populate_ClinicalData_From_RAVE.R**: This is the main ingestion engine. It uses the data_dictionary_elements_EDIT_ME.csv to dynamically identify and ingest all marked clinical variables from the raw RAVE forms into the clinicaldata table. Note: The "data_dictionary_elements_EDIT_ME.csv" must contain a "COSMOS" column.

## **Phase 4: Post-Ingestion Quality Control & Reporting**

The final phase ensures the data has been ingested correctly and provides a vital human-in-the-loop step for final validation.

-   **11_Generate_Manual_QC_Report.R**: This script performs a final quality control check by creating a report of randomly sampled records. This report is specifically designed to facilitate a **critical human-based review**. The user must **manually check** the data in the report against the original RAVE forms to verify that the data has been ingested correctly. This manual cross-referencing provides a high degree of confidence that the data in the warehouse accurately reflects the source.
-   **12_Populate_Dataset.R**: Now that the forms have been ingested correctly and the final quality control step has been performed, this short script populates the `dataset` table. The script should be edited to reflect the information of the specific dataset being ingested. Run once per dataset, as each run will add a new row.
-   **13_Level1_Data.R**: This script creates an analysis-ready ExpressionSet Object, combining the processed count matrix with the study data previously ingested into the MySQL database. The final part of this script stores a link to this data within the database itself in the `datalevel1` table. This script should only be run once per dataset as it appends rows.

## Synthetic validation dataset with known errors

To highlight what the pipeline can and cannot detect, the demo data contains 50 deliberately injected errors with a known ground truth.

| File | Contents |
|---|---|
| `Dummy/generate_synthetic_trial.R` | Rebuilds the demo dataset (seeded) |
| `Dummy/example/` | RAVE-style exports: `default`, `ie_2`, `dm`, `rd`, `vs`, `ae`, `eos` |
| `Dummy/ground_truth/injected_errors_key.csv` | Answer key: one row per injected error, with the script and issue type expected to detect it |
| `Dummy/manual_edit_reference/` | The completed versions of the manual-edit files (Critical/COSMOS flags, visit sequence) |

To regenerate the data, run from the project root:

```r
source("Dummy/generate_synthetic_trial.R")
```

**Running the demo**

1. Run `01` and `02`. Then copy both `data_dictionary_*_EDIT_ME.csv` files from `Dummy/manual_edit_reference/` into `Dummy/Validation_testing/` (this stands in for the manual edit).
2. Run `03`. Inspect `folders_to_sequence_MANUAL_EDIT.csv`, then copy in the reference version.
3. Run `04`, `05` and `06`.
4. Create the study record (see Phase 3), then run `08` to `13`.

**Expected results**

| Script | Expected detections |
|---|---|
| 01 | 1 duplicate subject removed; 2 subjects randomised before eligibility; 2 with End of Study before randomisation; 1 screen failure with a randomisation date. A warning about duplicate eligibility rows is also expected, because `ie_2` has one row per criterion. |
| 03 | The mistyped visit code `WK04` appears alongside `WK4` |
| 04 / 05 | Warning that `WK04` is not in the visit sequence; missing Week 12 visits for 3 subjects; near-empty Week 4 visits for 2 subjects |
| 06 | 45 issue rows covering all 35 injected field-level errors, with no false positives |
| 10 | Row-count failure for form `vs` (5 values from the `WK04` visit are not loaded) |

**Scope of the automated checks** 
The automated checks validate individual fields and subject-level status. They do not compare values across forms or across fields. The following are therefore **outside their scope** and still require manual or protocol-specific review. They are included in the demo as negative controls (see `injected_errors_key.csv`):

-   dates that are inconsistent across forms (e.g. an adverse event starting before consent)
-   values that are inconsistent across fields (e.g. age vs. date of birth)
-   values that are wrong but plausible (e.g. a weight of 87.4 kg recorded instead of 78.4 kg).

## RShiny Modules

We are now ready to look at the modules themselves and explore their functionality. For the below example, we have used the publicly available dataset [GSE37250](https://www.ncbi.nlm.nih.gov/geo/query/acc.cgi?acc=GSE37250), as this provides real-world data that as opposed to the simulated dataset provided in the repository.

------------------------------------------------------------------------

### SQL Query Module

The SQL query module (which can be found under `sandbox/Module_Query/Cosmos_query_app.R`) enables user to search for pre-written, executable queries via natural language. The module utilises an inverted index to marry up keywords with associated queries that researchers can use to explore the data.

When you run the app, you will be prompted to enter the Username and Password associated with the COSMOS database. In this case, it will be the information found on the instance you are running locally on MySQLWorkbench. This will usually be your username on your machine, or ‘root’ along with the password you use to access your local machine. If you run into an error such as below:
```{output}
Warning message:
In file(filename, "r", encoding = encoding) :
  cannot open file 'globals.R': No such file or directory
```

Please run the file from the project root:
```{r}
shiny::runApp("sandbox/module_ml/Cosmos_query_app.R")
```

Once open, the query tool will look like this:

![](images/clipboard-3155672157.png)

Here we can use free-text to search for matching queries using the top box. Lets use the example ‘subject’ which gives us the matching query ‘cosmos_showPatients’.

![](images/clipboard-2998516802.png)

In cases where there may be multiple associated queries matching to your search, you can find these using the drop down bar as below:

![](images/clipboard-1745748910.png)

If we now complete the studyID (in this case, it is 10) and press ‘Execute Query’, we will now see a list of all of the participant IDs present in our dataset:

![](images/clipboard-1260017505.png)

Some queries will require extra information. One example is ‘cosmos_getAllClinicalDataForSubject’ which required an anonymised ID as well as the StudyID to provide an output. Lets use the first ID found in our previous query to see all the clinical data for this subject.

![](images/clipboard-3579243784.png)

We can now view the specific clinical data for this participant and the associated values.

If you would like to save any of the data tables you have generated using the queries you can press the ‘Download’ button on the bottom left. This will open a popup allowing you to save this file in a specified directory as a CSV file.

![](images/clipboard-1952163796.png)

------------------------------------------------------------------------

### Exploratory Analysis Tool

The exploratory analysis tool can use an expression set object selected by the user to perform a number of exploratory data analysis methods as well as differential expression analysis. As for the Query module, this can be found under `sandbox/module_ml/expressionSet_ML.R`. As before, if running the script flags any errors, please run from the project root:

```{r}
shiny::runApp("sandbox/module_ml/expressionSet_ML.R")
```





#### Exploratory Data Analysis

The application can be used to generate low-dimension summary statistic plots of the sample median, mean and variance from high-dimensional omics data stored within an expression set object.

Lets first open the app, and press ‘Browse’ in the top left to find and upload our object, stored as an RDS file. Here we will choose the file provided in the 'Data' folder in this repository.

![](images/clipboard-4043002984.png)

![](images/clipboard-1269080823.png)

When the upload is complete, you need to complete the study number, as well as enter the Dataset ID in sections 2 and 3 respectively down the left handside (in our case this is 10 and 4). Once this is done, load the data with ‘Load Data’ and press ‘Summary Data’. This will show a summary of the data contained within the object we have just uploaded - here you can see there are 100 samples and 2000 features.

![](images/clipboard-4255091719.png)

Now our data is loaded, we can select clinical data for our exploratory plots using ‘6: Select Clinical Data to Use’. For this example we will choose Disease_state and hiv_status.

![](images/clipboard-498729010.png)

If you now press ‘7: Merge Clinical Data’, you will see another table produced, showing our chosen clinical features at the end:

![](images/clipboard-2497633563.png)

We can now select a column to use for some basic exploratory plots - by selecting ‘Disease_state’ from the dropdown and pressing ‘9: Exploratory Analysis’, we see a number of summary graphs produced, as well as a Principal Component Analysis (PCA) plot and hierarchical clustering for our three disease states.

![](images/clipboard-4236958932.png)

![](images/clipboard-543511274.png)

In layman’s terms, Prinicipal Component Analysis (PCA) is used to simplify complex data by emphasising variation and showing patterns in the dataset. For our PCA plot below, most of our data points have clustered together, regardless of disease state. However you could argue we have a few outliers shown on the far right of the graph.

Hierarchical clustering shows how points in our data are grouped together based on similarity - with the y-axis showing how far apart the clusters were when they were merged. Similarly to the PCA plot, we cannot see any obvious intraclass similarity, although you could argue there is similarity between some of the Latent Tuberculosis (LTB) samples and some of the Active Tuberculosis (ATB) samples, this would need further exploration through other methods to understand why these samples may be similar.

![](images/clipboard-3399704961.png)

#### Differential Expression (DE) Analysis


This part of the application uses the `limma` package to perform linear modelling on the omics data and display a volcano plot. We can also run Random Forest using our selected Clinical Data for Feature Importance.

If we press ‘10: Fit Linear Model’ we will be prompted to select two levels to compare - for our example lets choose ATB and LTB.

![](images/clipboard-2139497744.png)

If we now select ‘Confirm Level Selection’, a table of differential expression will be produced, including important summary statistics such as log fold-change, average expression, p-value and adjusted p-value.

![](images/clipboard-2927129300.png)

Below this, we can see the results of the differential expression analysis visually - presented as a volcano plot. By looking at the below graph we can see which genes are differentially expressed in the two levels that we chosen - those in the upper left and upper right quadrants are statistically significant with a large fold-change, down-regulated and up-regulated respectively in latent tuberculosis compared to active tuberculosis.

![](images/clipboard-2778029484.png)

These results can also be downloaded as a csv file, similarly to how the results are downloaded from our query in the previous module.

Finally, we can fit a Random Forest Model, ‘12: Use Clinical Data with Random Forest’ gives you the choice whether integrate clinical and omics data features for feature selection. ‘13: Random Forest Model’ will then fit the model.

![](images/clipboard-1827988449.png)

This will produce a table and a corresponding plot of Variable Importance which can be found below the volcano plot.

![](images/clipboard-2207991780.png)
