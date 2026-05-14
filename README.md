# COSMOS: **a FAIR-aligned infrastructure for clinical trial data validation, warehousing and interactive analysis**

Manuscript under review in ...\
Previous paper in this series (<https://doi.org/10.1177/17407745241304331>)\
Repository for previous paper (<https://github.com/uhkniazi/SCTU_SQLDB_Supplementary>)

# Supplementary Materials

## Introduction

The below material will act as a working practice document for the use of the Data Quality and Data Validation (DQ&DV) pipeline as well as the Shiny Applications that work in tandem with the COSMOS database.

This added functionality to the COSMOS ecosystem allows the infrastructure to bridge database management, data validation and visualisation to aid in scientific discovery and translational research. A further explanation of the database structure can be found [here](#0), along with a link to the published paper in SCT.

## Pre-Requisites

## Prerequisites

### Downloading and Installing R and RStudio

All Shiny apps require the user to have R and Rstudio downloaded and installed. To download the R programming language, visit [The Comprehensive R Archive Network](https://cran.r-project.org/) and download and install the latest distribution for your operating system.

![](images/clipboard-1583914630.png){alt=""}

For example, as a Windows user, you would select ‘Download R for Windows’, then click ‘base’ as below:

![](images/clipboard-950191346.png){alt=""}

Finally you will select ‘Download R-4.5 for Windows’ or whichever the most recent distribution is which will be displayed on this page.

![](images/clipboard-2013243176.png){alt=""}

To run the R shiny code, it is beneficial to have a graphical user interface. For this example we use (and recommend) RStudio which can be downloaded from [here](https://posit.co/downloads/) for free.

To install, follow the instructions to download the installer - first press ‘Download RStudio’

![](images/clipboard-589379295.png){alt=""}

This will take you to a separate webpage, where you want to install the Desktop application for your required operating system:

![](images/clipboard-3443378578.png){alt=""}

Once installed, RStudio can be opened like any other program you have already installed on your computer.

### Setting Up the Empty Database

The repository also contains a script to set up a test MySQL database, as well as demo data for demonstration purposes.

To download MySQL Workbench, the official graphical user interface tool for MySQL, visit [this link](https://dev.mysql.com/downloads/workbench/) and download the latest release for your operating system.

![](images/clipboard-347655468.png){alt=""}

Once downloaded, you will need to set up a new connection. This can be done by pressing the ‘+’ as below and filling out the necessary details (such as naming your connection). For any problems with this process, along with a deeper walk through of the MySQL Workbench interface, it is advisable to check the User Manual [here](#0)

![](images/clipboard-2469758541.png){alt=""}

Once you have this connection set up, you can use the ‘create_database_demo.sql’ file to populate the database. You first will need to click the icon for ‘open’ in MySQL Workbench (this is the second icon from the left) and navigate to the sql file you want to open.

![](images/clipboard-1559246423.png){alt=""}

If you now execute the open script (shift+control/cmd+enter), you will create the database called ‘cosmos_paper_demo’.

![](images/clipboard-1122016327.png){alt=""}

If you have done everything correctly, you will now see the database in your schema tab on the left hand side, with the appropriate tables populated.

![](images/clipboard-3117757843.png){alt=""}

### Required Packages

Before we are able to run the DQ&DV pipeline or either of the included RShiny modules, we need to ensure we have all necessary packages required on our system. You can run the below block of code to install all required dependencies.

```         
# List of required packages
required_packages <- c("shiny", "DT", "RMySQL", "DBI", 
                       "ggplot2", "randomForest", "MASS", 
                       "shinyWidgets", "ROCR", "tree", "carData",
                       "dendextend", "DBI", "ROCR", "methods",
                       "car", "LearnBayes")

# Install missing packages
missing_packages <- required_packages[!(required_packages %in% installed.packages()[,"Package"])]

if(length(missing_packages)) {
  install.packages(missing_packages, dependencies = TRUE)
}

# Load Bioconductor packages separately
if (!requireNamespace("BiocManager", quietly = TRUE)) {
  install.packages("BiocManager")
}

bioconductor_packages <- c("limma", "Biobase")
for (pkg in bioconductor_packages) {
  if (!pkg %in% installed.packages()[,"Package"]) {
    BiocManager::install(pkg)
  }
}

# Load all required packages
invisible(lapply(required_packages, function(pkg) suppressPackageStartupMessages(library(pkg, character.only = TRUE))))
```

## Data Quality and Data Validation (DQ&DV)

1- Subjects_check

Get a master list of subjects and some QC reporting.

2- Data_dictionary

Create a list of RAVE forms and the Data Elements, to be used to identify critical data elements.

3- Subject Folder Pairs

Create pairs for Subjects (i.e. patients) and Folders (i.e. visits) to assess the time points that exist for subjects.\
This will also create an CSV file which will need manual editing to assign chronological order to Folders.

4- Subject folder overlap heatmap

An overlap heatmap showing which subjects appear at what time point, giving a chronological overview. It also creates a table that can used to input into COSMOS Subjects table and Clinical Data Table.

5- Subject Folder Data Field Count

A count of how many data points exist for each subject stratified by folder or time point. This will create a table and heatmap. It will also update the data dictionary by adding information about how many times a variable is present and in which folder it was detected.

6- Focused_Data_Quality_Checks
