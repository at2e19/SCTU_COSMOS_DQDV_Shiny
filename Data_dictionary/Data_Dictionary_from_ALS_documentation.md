### Documentation: COSMOS Data Dictionary Creation Script (Base R)

This document provides a detailed explanation of the R script responsible for creating the foundational data dictionary for the COSMOS project. This script processes information derived from the RAVE Annotated Listing Specification (ALS) file, transforming it into structured, usable CSV files that serve as critical metadata for all subsequent data quality (DQ) and validation tasks.

#### **1. Purpose**

The primary purpose of this script is to:

-   Ingest metadata from two manually exported CSVs from the ALS Excel file.

-   Standardize column names for consistency.

-   Select only the essential columns required for COSMOS data quality.

-   Add a placeholder 'Critical' column to allow for manual identification of high-priority forms and data elements for targeted QC efforts.

-   Save the processed data dictionary components as clean CSV files, ready for manual enrichment and subsequent use in other R scripts.

This data dictionary serves as the single source of truth for understanding the structure, content, and expected quality of your RAVE data.

#### **2. Inputs**

This script requires two CSV files, which are assumed to be manually exported from specific tabs within the larger ALS Excel file:

-   **`ALS_Forms_to_CSVs.csv`**:

    -   **Purpose:** This file maps the formal RAVE form names to the actual CSV filenames generated during the RAVE data dump.

    -   **Expected Columns:**

        -   `FormName`: The official name of the RAVE form (e.g., "Demographics", "Medical History").

        -   `CSVFileName`: The corresponding filename of the CSV dump for that form (e.g., "DM.csv", "MH.csv").

-   **`ALS_Data_Elements.csv`**:

    -   **Purpose:** This file provides detailed specifications for each data element (field) within every RAVE form.

    -   **Expected Columns:**

        -   `FormName`: The RAVE form name to which the data element belongs.

        -   `FieldName`: The exact name of the data element (column header in the CSV dump).

        -   `Description`: A clear, human-readable description of the data element.

        -   `DataType`: The expected data type of the element (e.g., "Text" (for character or numeric data stored as text), "Date", "DropDownList").

        -   `IsMandatory`: Indicates whether the field is mandatory (e.g., "Yes", "No", or conditional).

        -   `CodedValues`: If the `DataType` is "DropDownList", this column lists the allowed categorical values. (Note: Complex parsing of this column may require manual review or further script development).

#### **3. Flow Logic (Step-by-Step)**

The script processes the input files through two main branches, one for forms mapping and one for data elements description, before saving the results.

##### **3.1. Process: Forms to CSVs Mapping (`ALS_Forms_to_CSVs.csv`)**

1.  **Load CSV:**

    -   The `ALS_Forms_to_CSVs.csv` file is loaded into an R data frame (`df_forms_to_csvs`).

    -   A check is performed to ensure the file exists. If not, an error is raised.

    -   `stringsAsFactors` is set to `FALSE` to prevent character strings from being converted into factors, which is generally good practice for data processing.

2.  **Rename Columns:**

    -   The script renames the input columns `FormName` to `RAVE_Form_Name` and `CSVFileName` to `RAVE_CSV_File_Name`. This ensures consistent and descriptive naming within your COSMOS R environment.

3.  **Select Columns:**

    -   Only the newly renamed columns (`RAVE_Form_Name`, `RAVE_CSV_File_Name`) are retained. All other columns from the original input CSV are explicitly dropped, keeping the data frame lean and focused.

4.  **Add 'Critical' Column (NA):**

    -   A new column named `Critical` is added to `df_forms_to_csvs`.

    -   This column is initialized with `NA` values for all rows. This is a placeholder for future manual input, where users can mark specific forms as 'Critical' for concentrated QC efforts.

##### **3.2. Process: Data Elements Description (`ALS_Data_Elements.csv`)**

1.  **Load CSV:**

    -   The `ALS_Data_Elements.csv` file is loaded into an R data frame (`df_data_elements`).

    -   A check is performed to ensure the file exists. If not, an error is raised.

2.  **Rename Columns:**

    -   Similar to the forms mapping, specific columns are renamed for consistency:

        -   `FormName` -\> `RAVE_Form_Name`

        -   `FieldName` -\> `Data_Element_Name`

        -   `Description` -\> `Data_Element_Description`

        -   `DataType` -\> `Data_Element_Type`

        -   `IsMandatory` -\> `Is_Mandatory`

        -   `CodedValues` -\> `Allowed_Coded_Values`

3.  **Select Columns:**

    -   Only the renamed, relevant columns (`RAVE_Form_Name`, `Data_Element_Name`, `Data_Element_Description`, `Data_Element_Type`, `Is_Mandatory`, `Allowed_Coded_Values`) are kept, and all other original columns are dropped.

4.  **Add 'Critical' Column (NA):**

    -   A new column named `Critical` is added to `df_data_elements`, initialized with `NA` values. This column serves the same purpose as in the forms mapping: to allow manual flagging of critical data elements that require prioritized quality control.

#### **4. Outputs**

The script produces two primary output files, saved in the specified `data/processed/` directory:

-   **`data_dictionary_forms_EDIT_ME.csv`**:

    -   **Content:** Contains a mapping of RAVE form names to their CSV filenames, with an added `Critical` column.

    -   **Purpose:** To inform which CSV files to load and to prioritize forms based on criticality. This file is intended for **manual editing** to flag critical forms.

-   **`data_dictionary_elements_EDIT_ME.csv`**:

    -   **Content:** Provides detailed metadata for each data element, including form association, description, data type, mandatory status, allowed coded values, and an added `Critical` column.

    -   **Purpose:** To serve as the definitive reference for defining validation rules and for understanding the expected structure and content of your RAVE data. This file is also intended for **manual editing** to flag critical data elements.

Both files are saved in CSV format to facilitate easy opening and editing in spreadsheet software (like Microsoft Excel or Google Sheets). The `_EDIT_ME` suffix explicitly indicates that these files require manual intervention before their full utility is realized.

#### **5. Usage Instructions**

1.  **Prepare Input Files:**

    -   Manually open your multi-tab ALS Excel file.

    -   Export the tab containing "Forms to CSVs Mapping" as a CSV (e.g., `ALS_Forms_to_CSVs.csv`).

    -   Export the tab containing "Data Elements Description" as a CSV (e.g., `ALS_Data_Elements.csv`).

    -   Place these two CSV files in the location specified by `path_forms_to_csvs` and `path_data_elements` in the R script.

2.  **Adjust Script Paths:**

    -   Open the R script in RStudio (or your preferred R environment).

    -   **Crucially**, update the `path_forms_to_csvs` and `path_data_elements` variables to accurately point to the directory where you saved your exported ALS CSV files.

    -   Verify that `output_dir` (default: `"data/processed/"`) is where you want the output CSVs to be saved. The script will create this directory if it doesn't exist.

3.  **Run the Script:**

    -   Execute the entire R script. It will print informational messages and warnings to your R console.

4.  **Manual Editing of Outputs:**

    -   Locate the newly generated `data_dictionary_forms_EDIT_ME.csv` and `data_dictionary_elements_EDIT_ME.csv` files in your `data/processed/` directory.

    -   Open these files in a spreadsheet editor.

    -   Manually fill in the `Critical` column for forms and data elements that you deem essential for your initial "low-hanging fruit" QC tasks (e.g., enter "Y" for critical, "N" for non-critical, or leave blank if unsure).

    -   **Save these CSVs.** Ensure you save them in CSV format, preserving your edits. These edited files will then be loaded by subsequent scripts in your COSMOS data quality workflow.

#### **6. Key Considerations**

-   **Manual Export:** This script relies on the manual export of ALS tabs to CSVs due to base R limitations with multi-tab Excel files.

-   **Column Name Matching:** Pay close attention to the column names used in `read.csv()` and the subsequent `names(df)[names(df) == "OldName"] <- "NewName"` lines. These must precisely match the headers in your exported CSVs. Adjust them if your ALS exports use different naming conventions.

-   **'CodedValues' Column:** The `Allowed_Coded_Values` column is imported as a character string. If the actual coded values are complex (e.g., multiple codes per cell, specific delimiters), you may need to implement additional R logic in later scripts to parse this column into a usable lookup table for validation. For the initial phase, a simple presence check against a manually defined list might suffice.

-   **`_EDIT_ME` Suffix:** The output files are deliberately named with `_EDIT_ME` to remind you that they require manual input before full integration into automated workflows.
