# Name: ml_ui.R
# Auth: u.niazi@soton.ac.uk
# Date: 16/01/2026
# Desc: UI for Expression Set Matrix Analysis Module with Database Login integration

ui <- fluidPage(
  
  # Application title
  titlePanel("Expression Set Matrix Analysis Module"),
  
  # Sidebar with a panel for inputs
  sidebarLayout(
    sidebarPanel(
      # --- DATABASE LOGIN SECTION (Integrated with Hybrid Logic) ---
      h4("0: Database Connection"),
      
      # Shows connection status (e.g., "Connected via DSN" or "DSN failed...")
      uiOutput("loginStatusUI"),
      
      # This output is only rendered if the automatic DSN connection fails.
      # It contains the User ID, Password, and "Connect to DB" button.
      uiOutput("outManualLoginFields"),
      
      tags$hr(),
      # --- END DATABASE SECTION ---
      
      h4("1: Study Selection"),
      helpText("Select a row from the table on the right and click Load."),
      
      # Button to trigger data loading from the selected table row
      # Replaces manual fileInput, inStudyID, and inDataID
      actionButton("loadData", "1: Load Selected Data"),
      
      # Button to trigger data summary
      actionButton("process", "2: Summary Data"),
      
      tags$hr(),
      
      # Dropdown for selecting options from column 2 of dfClinData
      selectInput("inClinicalVariables", "3: Select Clinical Data to Use", 
                  choices = NULL, multiple = T),
      actionButton("mergeClinicalData", "4: Merge Clinical Data"),
      
      # Dropdown for selecting column for plotting
      selectInput("inEDAcolumn", "5: Select Column for Exploratory plots:", choices = NULL),
      
      # Button to trigger exploratory analysis
      actionButton("explore", "6: Exploratory Analysis"),
      
      # Button to trigger exploratory analysis
      actionButton("linmodel", "7: Fit Linear Model"),
      
      # Add the level selection UI elements here, just before the download button
      uiOutput("levelSelection"),
      uiOutput("confirmLevels"),
      
      # download the differential expression table
      downloadButton('outDownloadLM', label = '8: Download Linear Model Results'),
      
      tags$hr(),
      
      ## add a button to use clinical data or not for the ML steps
      checkboxInput('inClinicalDataUseFlag', label = '9: Use Clinical Data with Random Forest'),
      
      # Button to trigger Random Forest
      actionButton("ranforest", "10: Random Forest Model"),
    ),
    
    # Show a plot of the generated distribution
    mainPanel(
      # Add a label above the table
      h3("Available Omics data sets"), 
      # Display the data frame
      DT::dataTableOutput("dataOutput"),
      # Text output for displaying results
      verbatimTextOutput("outputText1"),
      verbatimTextOutput("outputText2"),
      verbatimTextOutput("outputText3"),
      # Plot output
      plotOutput("edaPlot1"),
      plotOutput("edaPlot2"),
      plotOutput("edaPlot3"),
      plotOutput("edaPlot4"),
      plotOutput("edaPlot5"),
      ## display linear model output
      DT::dataTableOutput("outLinModel"),
      ## display volcano plot
      plotOutput("volcanoPlot"),
      # display random forest plot
      plotOutput('ranforestplot'),
      ## display RF model output
      DT::dataTableOutput("outRanForResults")
      # Placeholder for output elements
      # ...
    )
  )
)