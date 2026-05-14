# Name: query_ui.R
# Auth: u.niazi@soton.ac.uk
# Date: 09/12/2025 (Updated for Hybrid DSN/User-Pass Login)
# Desc: UI for the Shiny app for querying the database. Now supports 
#       automatic DSN connection (for VM) with manual login fallback (for local dev).

library(shiny)
library(DT) # DT is needed for DTOutput

ui = fluidPage(
  titlePanel("COSMOS Query Module"),
  
  sidebarLayout(
    sidebarPanel(
      
      h4("Database Login"),
      
      # =======================================================
      # HYBRID LOGIN UI (Dynamically controlled by server)
      # =======================================================
      # Shows connection status (e.g., "Connected via DSN" or "DSN failed...")
      uiOutput("outLoginStatus"),
      
      # This output is only rendered if the automatic DSN connection fails.
      # It contains the User ID, Password, and "Connect to DB" button.
      uiOutput("outManualLoginFields"), 
      
      tags$hr(), # Separator line
      
      # =======================================================
      
      # The main search interface
      h4("Query Search"),
      
      # 1. Search Box
      textInput('inSearchTerms', 'Search Terms:', value = '', placeholder = "e.g., show studies"),
      
      # 2. Matching Terms Output
      uiOutput("outMatchingTerms"),
      
      # 3. Arguments Input
      h4("Function Arguments"),
      uiOutput("outFunctionArgs"),
      
      # 4. Query Execution Button
      actionButton('inQueryButton', 'Query DB'),
      
      tags$hr(), # Separator line
      
      # 5. Download Button (Moved here for better visual grouping)
      downloadButton('outDownload', 'Download Query')
      
    ),
    mainPanel(
      h4("Query Results"),
      DTOutput('outQueryTable')
    )
  )
)