# Name: ml_server.R
# Auth: u.niazi@soton.ac.uk
# Date: 16/01/2026
# Desc: Integrate clinical and omics data (expression set object) and analyse

server <- function(input, output, session) { 
  ######### reactive values and globals
  
  # --- DATABASE CONNECTION LOGIC (Hybrid Login Pattern) ---
  rv <- reactiveValues(
    dbCon = NULL, 
    loggedIn = FALSE,      # Tracks successful connection (DSN or Manual)
    dsnFailed = FALSE,     # Flag to indicate if DSN failed (triggers manual UI)
    currentExpSet = NULL,  # NEW: Holds the automatically loaded ExpressionSet
    selectedData = NULL    # NEW: Holds metadata for the selected row (StudyID, etc)
  )
  
  # Automatic DSN attempt on startup
  withProgress(message = 'Attempting DSN Connection...', {
    conn <- tryCatch({
      cosmos_login_dsn()
    }, error = function(e) {
      rv$dsnFailed <- TRUE
      return(NULL)
    })
    
    if (!is.null(conn) && inherits(conn, 'DBIConnection')) {
      rv$dbCon <- conn
      rv$loggedIn <- TRUE
    }
  })
  
  # UI for Manual Login fallback
  output$outManualLoginFields = renderUI({
    if (rv$dsnFailed && !rv$loggedIn) {
      tagList(
        textInput("dbUser", "Username", value = ""),
        passwordInput("dbPass", "Password", value = ""),
        actionButton("connectDB", "Connect to COSMOS")
      )
    }
  })
  
  output$loginStatusUI <- renderUI({
    if (rv$loggedIn) {
      tags$span(style = "color: green; font-weight: bold;", "Status: Connected to COSMOS")
    } else if (rv$dsnFailed) {
      tags$span(style = "color: red; font-weight: bold;", "Status: DSN Failed - Please Login Manually")
    } else {
      tags$span(style = "color: blue;", "Status: Connecting...")
    }
  })
  
  # Manual Login handler
  observeEvent(input$connectDB, {
    req(input$dbUser, input$dbPass)
    tryCatch({
      conn <- cosmos_login_userpass(input$dbUser, input$dbPass, database = gcDatabaseName)
      if (!is.null(conn)) {
        rv$dbCon <- conn
        rv$loggedIn <- TRUE
        rv$dsnFailed <- FALSE 
      }
    }, error = function(e) {
      showNotification(paste("Connection failed:", e$message), type = "error")
    })
  })
  
  # Helper to access connection safely
  getCon <- function() {
    if (!rv$loggedIn || is.null(rv$dbCon)) {
      showNotification("Please connect to the database first.", type = "warning")
      return(NULL)
    }
    return(rv$dbCon)
  }
  # --- END DATABASE LOGIC ---
  
  ## reactive value to set flag TRUE or FALSE using checkbox
  ## this is used with the random forest step later 
  ## to decide if selected clinical data will be used in the RF step
  bUseClinical <- reactiveVal(FALSE)
  ## function to update this reactive value
  observeEvent(input$inClinicalDataUseFlag, {
    bUseClinical(input$inClinicalDataUseFlag) # update the flag
  })
  
  ############# globals and utility functions
  oExp.global = NULL
  dfLMResults.global = NULL
  cvClinicalDataChoices.global = NULL
  
  ## utility function for volcano plot
  f_plotVolcano2 = function(dfGenes, main='', p.adj.cut = 0.1, fc.lim = c(-3, 3)){
    p.val = -1 * log10(dfGenes$P.Value)
    fc = dfGenes$logFC
    # cutoff for p.value y.axis
    y.cut = -1 * log10(0.05)
    col = rep('lightgrey', times=length(p.val))
    #c = which(dfGenes$adj.P.Val < p.adj.cut)
    c = 1:30 ## top 30 features to label
    col[c] = 'red'
    plot(fc, p.val, pch=20, xlab='Log Fold Change', ylab='-log10 P.Value', col=col, main=main, xlim=fc.lim)
    abline(v = 0, col='grey', lty=2)
    abline(h = y.cut, col='red', lty=2)
    # identify these features
    g = c#which(p.val > y.cut)
    lab = rownames(dfGenes)[g]
    text(dfGenes$logFC[g], y = p.val[g], labels = lab, pos=2, cex=1)
  }
  
  ## check if a numeric only containing character vector
  ## can be converted to numeric data type
  ## this is because the database stores everything at a text format
  ## leaving the end user to decide on specific conversions during the
  ## analysis.
  char_to_numeric_or_factor <- function(char_vec) {
    # Remove leading < or >, trailing non-numeric characters, and trailing + or -
    cleaned_vec <- gsub("^(<|>)+|[^[:digit:].-]+|[+-]+$", "", char_vec)
    
    if (all(grepl("^-?[[:digit:].]+$", cleaned_vec) | is.na(cleaned_vec))) {
      return(as.numeric(cleaned_vec))
    } else {
      return(as.factor(char_vec))
    }
  }
  
  # --- ENRICHED DATA TABLE FUNCTION ---
  # display the data sets from available studies
  dfAvailableStudies <- function(){
    dbCon <- getCon()
    if(is.null(dbCon)) return(data.frame())
    
    dfStudies = cosmos_showStudies(dbCon)
    df = data.frame()
    iStudyIDs = dfStudies$idStudy
    for (i in seq_along(iStudyIDs)){
      df = rbind(df, cosmos_showOmicsData(dbCon, iStudyIDs[i]))
    }
    
    ## merge the study and data tables
    dfMerged = merge.data.frame(dfStudies, df, by.x='idStudy', by.y='Study_idStudy')
    
    # create file path regex logic
    core_path = sub("^.*?(?=Study_Data)", "", dfMerged$Location, perl = TRUE)
    final_path = file.path(core_path, dfMerged$FileName)
    dfMerged$FilePath = final_path
    
    # Filtering Logic
    # 1. Only show Expression Set Objects
    dfMerged = dfMerged[grep("expression set object", dfMerged$Type, ignore.case = TRUE), ]
    
    # 2. PLACEHOLDER: Some users will only be allowed to see specific studies
    # This is where we can filter based on a config file or variable
    # if (exists("gcAllowedStudies")) dfMerged = dfMerged[dfMerged$idStudy %in% gcAllowedStudies, ]
    
    # 3. PLACEHOLDER: Filter for "Analysis ready" keywords for specific VM applications
    # dfMerged = dfMerged[grep("Analysis ready", dfMerged$Type, ignore.case = TRUE), ]
    
    return(dfMerged[,c('idStudy', 'StudyName', 'Disease', 'OmicsDataType', 'Tissue', 'Type', 'idDataset', 'idDataLevel1', 'FilePath')])
  }
  
  ## append clinical data selected to the expression set object
  ## pData pheno data slot
  dfGetSelectedClinicalData = function(cvChoices, dfPdata, id, db){
    ## read selected data from database
    ## append each clinical data to the dfPdata dataframe
    dfRet = dfPdata
    for (i in seq_along(cvChoices)){
      # read selected clinical data for matching omics data from db
      dfCD = cosmos_getAnyTimePointClinicalDataForOmics(db, id, cvChoices[i])  
      dfCD = dfCD[,c('idOmicsSample', 'idUnit_omics', cvChoices[i])]
      # merge the new clinical data column with the existing data
      dfMerged = merge.data.frame(dfPdata, dfCD, by.x='DB_Omics_Sample_id', 
                                  by.y='idOmicsSample')
      dfMerged = dfMerged[,c(colnames(dfPdata), cvChoices[i])]
      if (!identical(dfMerged$DB_Omics_Sample_id, dfRet$DB_Omics_Sample_id)){
        warning('in dfGetSelectedClinicalData - check for mismatch of omics ids')
      }
      # some acrobatics to have clean column names
      cn = colnames(dfRet)
      dfRet = cbind(dfRet, dfMerged[,cvChoices[i]])
      colnames(dfRet) = c(cn, cvChoices[i])
    }
    return(dfRet)
  }
  
  # Disconnect on session end
  onStop(function() {
    db_conn = isolate(rv$dbCon)
    if (!is.null(db_conn) && inherits(db_conn, 'DBIConnection')) {
      dbDisconnect(db_conn)
    }
  })
  
  ########################## end globals and utility functions
  
  # Display the data frame - Hiding technical IDs and FilePath
  output$dataOutput <- DT::renderDataTable({
    DT::datatable(dfAvailableStudies(), selection = 'single', 
                  options = list(columnDefs = list(
                    list(visible=FALSE, targets=c(7, 8, 9)) # Hide idDataset, idDataLevel1, FilePath
                  )))
  })
  
  # --- AUTOMATED LOADING LOGIC ---
  # Replaces the old fileInput observation. Triggered by row selection and button click.
  observeEvent(input$loadData, {
    req(input$dataOutput_rows_selected)
    
    # Get metadata for the selected row
    allData <- dfAvailableStudies()
    selectedRow <- allData[input$dataOutput_rows_selected, ]
    rv$selectedData <- selectedRow # Store metadata (StudyID, etc) for later
    
    # Use gcShareRoot from globals.R to build the absolute path
    fullPath <- file.path(gcShareRoot, selectedRow$FilePath)
    
    withProgress(message = paste('Loading', selectedRow$StudyName, '...'), {
      tryCatch({
        rv$currentExpSet <- readRDS(fullPath)
        showNotification("Dataset loaded successfully!", type = "message")
      }, error = function(e) {
        showNotification(paste("Failed to load RDS:", e$message), type = "error")
      })
    })
  })
  
  # Function to process the data and display output
  observeEvent(input$process, {
    if (!is.null(rv$currentExpSet)) {
      # Perform some operations on the data
      iDims <- dim(rv$currentExpSet)
      dfPdata = pData(rv$currentExpSet)
      
      output$outputText1 = renderPrint(iDims)
      output$outputText2 = renderPrint(head(dfPdata))
      
      # Use the study ID captured from the selected row automatically
      iStudyID <- rv$selectedData$idStudy
      dbCon <- getCon()
      if(is.null(dbCon)) return()
      dfClinData = cosmos_showAvailableClinicalData(dbCon, iStudyID)
      
      # Display a multi selection box based on available clinical variables
      updateSelectInput(session, inputId = "inClinicalVariables",
                        choices = unique(dfClinData$Type)) 
      
      oExp.global <<- rv$currentExpSet
      
    } else {
      output$outputText1 <- renderPrint("Please load data from the browser table first.")
    }
  })
  
  # Function to merge chosen clinical data with omics data
  observeEvent(input$mergeClinicalData, {
    # if the clinical data has been chosen
    if (!is.null(input$inClinicalVariables)){
      dbCon <- getCon()
      if(is.null(dbCon)) return()
      
      # Use the data ID captured from the selected row automatically
      iDataID = rv$selectedData$idDataset
      cvChoices = input$inClinicalVariables
      if (is.null(cvChoices)) cvChoices = 'Visit_Type'
      pData(oExp.global) <<- dfGetSelectedClinicalData(cvChoices, pData(oExp.global),
                                                       iDataID, dbCon)
      ## check if data format for choices need updating
      for (i in 1:length(cvChoices)){
        pData(oExp.global)[, cvChoices[i]] <<- char_to_numeric_or_factor(pData(oExp.global)[, cvChoices[i]])
      }
      
      ## update the global variable holding selected clinical data
      ## this will be used later in the random forest step
      cvClinicalDataChoices.global <<- cvChoices
      output$outputText2 = renderPrint(head(pData(oExp.global)))
      output$outputText3 = renderPrint(summary(pData(oExp.global)))
      
      ## populate the selection box of available variables for EDA
      ## choose only factor variables 
      # Read the data frame
      dfSample = pData(oExp.global)
      cn = colnames(dfSample)
      ## select factor columns
      f = sapply(cn, function(x) is.factor(dfSample[,x]))
      cn = cn[f]
      
      # Update the selectInput for factor column selection
      ## in order to prevent auto selection keyword NULL is used in qoutes
      ## this is unlikely to be an actual column name
      updateSelectInput(session, inputId = "inEDAcolumn", 
                        choices = cn, selected = 'NULL')
    }
  })
  
  # Function to perform exploratory analysis
  ## this will a some high level plots like PCA
  observeEvent(input$explore, {
    if (!is.null(oExp.global) && !(input$inEDAcolumn == '')) {
      ## download the library
      library(downloader)
      url = 'https://raw.githubusercontent.com/uhkniazi/CDiagnosticPlots/experimental/CDiagnosticPlots.R'
      download(url, 'CDiagnosticPlots.R')
      
      # load the required packages
      source('CDiagnosticPlots.R')
      # delete the file after source
      unlink('CDiagnosticPlots.R')
      
      # Read the data frame
      dfSample = pData(oExp.global)
      oDiag.1 = CDiagnosticPlots(exprs(oExp.global), 'EDA')
      ## remove random jitter from pca and hca plots
      ## change parameters 
      l = CDiagnosticPlotsGetParameters(oDiag.1)
      l$PCA.jitter = F
      l$HC.jitter = F
      oDiag.1 = CDiagnosticPlotsSetParameters(oDiag.1, l)
      fBatch = dfSample[,input$inEDAcolumn]
      
      df = as.data.frame(table(fBatch))
      colnames(df)[1] = input$inEDAcolumn
      output$outputText1 = renderPrint(df)
      
      # generate the EDA plots
      output$edaPlot1 = renderPlot({
        if (nlevels(fBatch) > 3) par(mfrow=c(1,2))
        boxplot.median.summary(oDiag.1, fBatch, axis.label.cex = 1)
      })
      
      output$edaPlot2 = renderPlot({
        if (nlevels(fBatch) > 3) par(mfrow=c(1,2))
        plot.mean.summary(oDiag.1, fBatch, axis.label.cex = 1)
      })
      
      output$edaPlot3 = renderPlot({
        if (nlevels(fBatch) > 3) par(mfrow=c(1,2))
        plot.sigma.summary(oDiag.1, fBatch, axis.label.cex = 1)
      })
      
      output$edaPlot4 = renderPlot({
        if (nlevels(fBatch) > 3) par(mfrow=c(1,2))
        plot.PCA(oDiag.1, fBatch)
      })
      
      output$edaPlot5 = renderPlot({
        if (nlevels(fBatch) > 3) par(mfrow=c(1,2))
        plot.dendogram(oDiag.1, fBatch, labels_cex = 1)
      })
    } else {
      output$outputText1 <- renderPrint("Please load data and select a column first.")
    }
  })
  
  ## function to fit linear model
  ## todo - currently we are only dealing with 2 level factors as it is the most
  ## common scenario
  observeEvent(input$linmodel, {
    if (!is.null(oExp.global) && !(input$inEDAcolumn == '')) {
      oExp.local = oExp.global
      ## format the design matrix
      fGroups = pData(oExp.local)[, input$inEDAcolumn]
      ## check if any NA's 
      i = which(is.na(fGroups))
      ## if there are NAs drop those samples
      if (length(i) > 0){
        oExp.local = oExp.local[, -i]
      }
      ## in case removing NAs have left empty factor levels
      fGroups = droplevels(pData(oExp.local)[, input$inEDAcolumn])
      ## if nlevels is only 1
      ## the class grouping still has at least 2 levels 
      ## as too many NAs may create this problem
      if (nlevels(fGroups) < 1) {
        output$outputText1 <- renderPrint("Selected factor has too many missing values")
        return(-1)
      }
      
      ## check if fGroups has more than two levels
      ## ask user to select 2 levels for comparison
      if (nlevels(fGroups) > 2) {
        # Use pickerInput from shinyWidgets
        output$levelSelection <- renderUI({
          pickerInput(
            "selectedLevels",
            "Select Two Levels to Compare:",
            choices = levels(fGroups),
            multiple = TRUE,
            selected = levels(fGroups)[1:2],
            options = list(maxItems = 2)
          )
        })
        
        # Add a button to confirm level selection
        output$confirmLevels <- renderUI({
          actionButton("confirmLevelSelection", "Confirm Level Selection")
        })
        
        # Now, observe the confirm button event
        observeEvent(input$confirmLevelSelection, {
          if (length(input$selectedLevels) == 2) {
            # User has selected two levels, proceed with analysis
            selected_levels <- input$selectedLevels
            #fGroups_subset <- factor(fGroups[fGroups %in% selected_levels])
            oExp.local <- oExp.local[, fGroups %in% selected_levels]
            ## update the pData if any factor levels are not valid
            pData(oExp.local) = droplevels.data.frame(pData(oExp.local))
            fGroups = pData(oExp.local)[, input$inEDAcolumn]
            mData = exprs(oExp.local)
            ## fit limma model
            design = model.matrix(~ fGroups)
            lm.1 = lmFit(mData, design)
            lm.1 = eBayes(lm.1)
            
            dfResults = topTable(lm.1, coef=2, adjust='BH', number=Inf)
            
            # Display the data frame
            output$outLinModel <- DT::renderDataTable({
              DT::datatable(dfResults, caption = paste0(levels(fGroups)[2], ' VS ', levels(fGroups)[1]))
            })
            
            ## update the global variable
            dfLMResults.global <<- dfResults
            
            ## volcano plot of results
            output$volcanoPlot = renderPlot({
              f_plotVolcano2(dfResults, main = 'Volcano Plot', fc.lim = range(dfResults$logFC))
            })
            # Remove the level selection UI elements
            output$levelSelection <- renderUI(NULL)
            output$confirmLevels <- renderUI(NULL)
            
            ## update global value for expression set object
            oExp.global <<- oExp.local
          } else {
            output$outputText1 <- renderPrint("Please select exactly two levels.")
          }
        })
      } else {
        mData = exprs(oExp.local)
        ## fit limma model
        design = model.matrix(~ fGroups)
        lm.1 = lmFit(mData, design)
        lm.1 = eBayes(lm.1)
        
        dfResults = topTable(lm.1, coef=2, adjust='BH', number=Inf)
        
        # Display the data frame
        output$outLinModel <- DT::renderDataTable({
          DT::datatable(dfResults, caption = paste0(levels(fGroups)[2], ' VS ', levels(fGroups)[1]))
        })
        
        ## update the global variable
        dfLMResults.global <<- dfResults
        
        ## volcano plot of results
        output$volcanoPlot = renderPlot({
          f_plotVolcano2(dfResults, main = 'Volcano Plot', fc.lim = range(dfResults$logFC))
        })
      }
    } else {
      output$outputText1 <- renderPrint("Please load data and select a feature covariate first.")
    }
  })
  
  ## export the csv of this clinical data for editing
  ## download button
  ## remove this option eventually
  output$outDownloadLM = downloadHandler(filename = function(){
    paste0(gsub('[[:punct:]]', '', runif(1)), '.csv')
  }, 
  content=function(file){
    tryCatch(expr = {
      dfOut = dfLMResults.global
      write.csv(dfOut, file, row.names = T)
    }, error=function(e) return(NULL))
  })
  
  ## function to fit random forest
  ## check if the selected class variable is a 2 level factor
  observeEvent(input$ranforest, {
    if ((!is.null(oExp.global) && !(input$inEDAcolumn == '')) &&
        nlevels(pData(oExp.global)[, input$inEDAcolumn]) == 2) {
      # load data from global variable
      # check for NAs and remove those
      oExp.local = oExp.global
      ## format the design matrix
      fGroups = pData(oExp.local)[, input$inEDAcolumn]
      ## check if any NA's 
      i = which(is.na(fGroups))
      ## if there are NAs drop those samples
      if (length(i) > 0){
        oExp.local = oExp.local[, -i]
      }
      fGroups = pData(oExp.local)[, input$inEDAcolumn]
      mData = exprs(oExp.local)
      cvTop100 = NA
      if(!require(downloader) || !require(methods)) stop('Library downloader and methods required')
      
      url = 'https://raw.githubusercontent.com/uhkniazi/CCrossValidation/experimental/CCrossValidation.R'
      download(url, 'CCrossValidation.R')
      
      ## select top variables from the differential analysis
      dfResults = dfLMResults.global
      # Find the column name that contains "pvalue" (case-insensitive)
      pvalue_col <- grep("p\\.?value", colnames(dfResults), ignore.case = TRUE, value = TRUE)[1]
      # Check if a matching column was found
      if (!is.na(pvalue_col)) {
        # Sort the data frame by the identified p-value column
        dfResults_sorted <- dfResults[order(dfResults[[pvalue_col]]), ]
        
        # Get the top 100 features
        cvTop100 <- rownames(dfResults_sorted)[1:100]
      } else {
        print("Error: No p-value column found in dfResults.")
      }
      
      mData = mData[rownames(mData) %in% cvTop100, ]
      # load the required packages
      source('CCrossValidation.R')
      # delete the file after source
      unlink('CCrossValidation.R')
      
      dfData = data.frame(t(mData))
      
      ## check if the selected clinical data should also be used for random forest
      bFlag = bUseClinical() # current value of flag
      if (bFlag && !(is.null(cvClinicalDataChoices.global))){
        cvChoices = cvClinicalDataChoices.global[!(cvClinicalDataChoices.global %in% input$inEDAcolumn)]
        cn = colnames(dfData)
        dfData = cbind(dfData, pData(oExp.local)[, cvChoices])
        colnames(dfData) = c(cn, cvChoices)
        ## there may be NAs in the new clinical data added
        ## clean those up - this can be done in previous step as well 
        ## where we create the fGroups variable
        dfData$fGroups = fGroups
        dfData = na.omit(dfData)
        ## if any factors has empty levels after removing NAs
        dfData = droplevels.data.frame(dfData)
        fGroups = dfData$fGroups
        ## drop the last column which was fGroups
        dfData = dfData[, -(ncol(dfData))]
      }
      
      ## check if after adding clinical data
      ## the class grouping still has 2 levels 
      ## as too many NAs may create this problem
      if (nlevels(fGroups) != 2) {
        output$outputText1 <- renderPrint("Selected clinical data has too many missing values")
        return(-1)
      }
      
      df = as.data.frame(table(fGroups))
      colnames(df)[1] = input$inEDAcolumn
      output$outputText1 = renderPrint(df)
      
      oVar.r = CVariableSelection.RandomForest(dfData, fGroups, boot.num = 20, big.warn = F)
      
      ## RF plot of results
      output$ranforestplot = renderPlot({
        plot.var.selection(oVar.r)
      })
      
      ## display variable importance results
      # Display the data frame
      output$outRanForResults <- DT::renderDataTable({
        DT::datatable(CVariableSelection.RandomForest.getVariables(oVar.r),
                      caption = paste0('Variable Importance Plots'))
      })
      
    } else {
      output$outputText1 <- renderPrint("Please load data and select a feature covariate first with only 2 groups.")
    }
  })
}