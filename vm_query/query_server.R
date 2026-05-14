# Name: query_server.R
# Auth: u.niazi@soton.ac.uk
# Date: 09/12/2025 (Updated for Hybrid DSN/User-Pass Login)
# Desc: Server logic for the Shiny app for querying the database.
#       Implements Hybrid Connection: Attempts DSN first (VM), falls back to 
#       manual User/Pass login (local dev).

# NOTE: globals.R will be sourced by the Shiny environment/App file
# It provides the required libraries, dbCon (to be removed), and the index (lCosmos_Index)

server = function(input, output, session){
  
  # =======================================================================
  # STATE: Initialize Reactive Values and Attempt DSN Connection
  # =======================================================================
  rv <- reactiveValues(
    dbCon = NULL, 
    lastQuery = NULL,
    loggedIn = FALSE,      # Tracks successful connection (DSN or Manual)
    dsnFailed = FALSE      # NEW: Flag to indicate if DSN failed (triggers manual UI)
  )
  
  # --- Attempt Automatic DSN Connection on Startup ---
  # This block runs once when the session starts.
  withProgress(message = 'Attempting DSN Connection...', {
    conn <- tryCatch({
      # 1. Attempt DSN connection using the new utility function
      cosmos_login_dsn()
    }, error = function(e) {
      # 2. DSN failed (expected when running locally). Set flag for manual fallback.
      rv$dsnFailed <- TRUE
      print(paste("DSN connection failed. Falling back to manual login. Error:", e$message))
      return(NULL)
    })
    
    # 3. Handle success if DSN worked
    if (!is.null(conn) && inherits(conn, 'DBIConnection')) {
      rv$dbCon <- conn
      rv$loggedIn <- TRUE
      message("SUCCESS: Connected via DSN.")
    }
  }) # End withProgress for startup DSN attempt
  
  
  # =======================================================================
  # HYBRID LOGIN UI OUTPUTS (Dynamically reflecting connection state)
  # =======================================================================
  
  # Renders the User ID/Password inputs only if the DSN attempt failed.
  output$outManualLoginFields = renderUI({
    # Only render manual login fields if DSN failed AND we are not logged in
    if (rv$dsnFailed && !rv$loggedIn) {
      tagList(
        textInput("inDBUser", "User ID", value = "", placeholder = "Username"),
        passwordInput("inDBPass", "Password", value = "", placeholder = "Password"),
        actionButton("inLoginButton", "Connect to DB")
      )
    }
  })
  
  # Renders the connection status message.
  output$outLoginStatus = renderUI({
    if (rv$loggedIn) {
      # Show green success message if connected (DSN or manual)
      div(class = "bg-green-100 text-green-800 p-2 rounded", "Connected to Database.")
    } else if (rv$dsnFailed) {
      # Show yellow warning/fallback message if DSN failed
      div(class = "bg-yellow-100 text-yellow-800 p-2 rounded", 
          "DSN failed. Please login manually using credentials.")
    } else {
      # Default loading message while DSN is being attempted
      div(class = "bg-blue-100 text-blue-800 p-2 rounded", "Attempting automatic DSN login...")
    }
  })
  
  # =======================================================================
  # MANUAL LOGIN HANDLER (Only used if DSN failed and user clicks button)
  # =======================================================================
  observeEvent(input$inLoginButton, {
    # Check 1: Ensure this is only processed if the DSN failed flag is active
    if (!rv$dsnFailed) return() 
    
    # Check 2: Basic validation for user input
    if (input$inDBUser == "" || input$inDBPass == "") {
      showModal(modalDialog(title = "Login Required", "Please enter both User ID and Password.", easyClose = TRUE))
      return()
    }
    
    withProgress(message = 'Connecting to Database...', {
      # 3. Attempt manual connection using the dedicated User/Pass function
      conn <- tryCatch({
        cosmos_login_userpass(user = input$inDBUser, pass = input$inDBPass)
      }, error = function(e) {
        showModal(modalDialog(title = "Connection Failed", paste("Error:", e$message), easyClose = TRUE))
        return(NULL)
      })
      
      # 4. Handle result
      if (!is.null(conn) && inherits(conn, 'DBIConnection')) {
        rv$dbCon <- conn
        rv$loggedIn <- TRUE
        # Reset dsnFailed to hide manual inputs upon successful manual login
        rv$dsnFailed <- FALSE 
        message("SUCCESS: Connected via Manual Login.")
      } else {
        rv$dbCon <- NULL
        rv$loggedIn <- FALSE
      }
    })
  }) # End observeEvent(inLoginButton)
  
  # =======================================================================
  # CLEANUP & EXISTING APPLICATION LOGIC
  # =======================================================================
  
  # Clean up logic (disconnect when session ends)
  onStop(function() {
    db_conn = isolate(rv$dbCon)
    if (!is.null(db_conn) && inherits(db_conn, 'DBIConnection')) {
      dbDisconnect(db_conn)
    }
  })
  
  # Function to ensure connection exists before querying
  ensure_db_ready = reactive({
    # Checks the shared 'loggedIn' state regardless of DSN or Manual method
    if (!rv$loggedIn || is.null(rv$dbCon)) {
      # We no longer display a modal here as the UI now dynamically shows the status
      # and login inputs. We just stop the reactive chain.
      stop("Database connection not established.") 
    }
    return(TRUE)
  })
  
  # ------------------------------------
  # 1. Matching Terms
  # ------------------------------------
  reOutMatchingTerms = reactive({
    # Added dependency check to ensure we only run queries if connected
    ensure_db_ready()
    
    ## get full list of optional queries if query has not
    ## been typed by user
    if (input$inSearchTerms == '') {
      return(Reduce(union, lCosmos_Index))
    }
    cvSplit = cvParseUserInput(input$inSearchTerms)
    lIndex = lCosmos_Index[cvSplit]
    lIndex = lIndex[!sapply(lIndex, is.null)]
    Reduce(intersect, lIndex)
  })
  
  ### render function choices 
  output$outMatchingTerms = renderUI({
    ##print('renderUI outMatchingTerms called')
    selectInput('inSelectedTerm', 'Select a matching query for Database', 
                choices = reOutMatchingTerms())
  })
  
  ### after selecting function choice
  ### provide user with optional arguments
  reOutFunctionArgs = reactive({
    #print(input$inSelectedTerm)
    ## if first function has not yet been selected on 
    ## start of app, call to formals can give error 
    ## use try catch to send back default value
    tryCatch(expr = as.list(formals(get(input$inSelectedTerm))),
             error=function(e)list('dbCon'='dbCon'))
  })
  
  output$outFunctionArgs = renderUI({
    ## the number of boxes displayed will depend on number of arguments
    lArgs = reOutFunctionArgs()
    #print(lArgs)
    ## display text input boxes
    lapply(1:length(lArgs), function(i) {
      ## check if first input is the dbCon as it is a variable passed by the server
      ## no need for user to input
      if (names(lArgs)[i] == 'dbCon'){
        # Value is fixed to 'dbCon' since the actual connection object is rv$dbCon
        textInput(paste0('inFunctionArgs', i), paste0(names(lArgs)[i]), value = 'dbCon')
      } else textInput(paste0('inFunctionArgs', i), paste0(names(lArgs)[i]))
    })
  })
  
  # ------------------------------------
  # 2. Query Execution
  # ------------------------------------
  ## after pressing the query DB button
  ## the event reactive is called to extract the arguments
  ## from the boxes and run the query
  reQueryButton = eventReactive(input$inQueryButton, {
    # Check connection status before proceeding
    ensure_db_ready()
    
    lArgs = reOutFunctionArgs()
    inputValues = lapply(1:length(lArgs), function(i) {
      input[[paste0("inFunctionArgs", i)]]
    })
    
    # CRITICAL FIX: Use the REACTIVE dbCon (rv$dbCon) for the first argument
    # which is always the database connection object.
    inputValues[[1]] = rv$dbCon
    
    # Perform the database query
    dfResult = tryCatch(expr = {
      do.call(get(input$inSelectedTerm), inputValues)
    }, error = function(e) {
      showModal(modalDialog(
        title = "Query Error",
        paste("An error occurred during query execution:", e$message),
        easyClose = TRUE
      ))
      return(data.frame(Error = e$message))
    })
    
    rv$lastQuery <- dfResult
    return(dfResult)
  })
  
  # ------------------------------------
  # 3. Outputs
  # ------------------------------------
  ## function to display the table
  output$outQueryTable = renderDT({
    # Must explicitly call reQueryButton()
    reQueryButton()
  })
  
  ## download button
  output$outDownload = downloadHandler(filename = function(){
    paste0(gsub('[[:punct:]]', '', runif(1)), '.csv')
  }, 
  content=function(file){
    # Ensure rv$lastQuery is not NULL
    req(rv$lastQuery)
    tryCatch(expr = {
      write.csv(rv$lastQuery, file, row.names = F)
    }, error=function(e) return(NULL))
  })
  
}