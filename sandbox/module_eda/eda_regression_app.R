# Name: eda_regression_app.R
# Auth: u.niazi@soton.ac.uk
# Date: 18/12/2024
# Desc: import csv generated from query app, and make plots and regression

library(shiny)
library(plotly)
library(MASS)

ui <- fluidPage(
  titlePanel("EDA Module - Regression"),
  sidebarLayout(
    sidebarPanel(
      fileInput("file1", "Choose CSV File",
                accept = c("text/csv",
                           "text/comma-separated-values,text/plain",
                           ".csv")),
      selectInput("selected_cols", "Plots: Select Columns", choices = NULL, multiple = TRUE),
      selectInput("responseVar", "Regression: Select Response Variable", choices = NULL),
      selectInput("predictorVars", "Regression: Select Predictor Variables", choices = NULL, multiple = TRUE),
      actionButton("runRegression", "Run Regression")
    ),
    mainPanel(
      verbatimTextOutput("summary_output"),
      plotlyOutput("plot_output"),
      verbatimTextOutput("regressionOutput"),
      plotlyOutput("residualPlots")
    )
  )
)

server <- function(input, output) {
  # Reactive value to store the data frame
  data <- reactiveVal()
  
  # Read the CSV file and update the reactive value
  observeEvent(input$file1, {
    data(read.csv(input$file1$datapath, stringsAsFactors = T, row.names = 'idUnit'))
  })
  
  # Update the choices for the selectInput dynamically
  observeEvent(data(), {
    updateSelectInput(inputId = "selected_cols",
                      choices = names(data()))
  })
  
  # Display the summary of the selected columns
  output$summary_output <- renderPrint({
    req(input$selected_cols, data())
    summary(data()[, input$selected_cols])
  })
  
  # Display the plots of the selected columns
  output$plot_output <- renderPlotly({
    req(input$selected_cols, data())
    
    plots <- lapply(input$selected_cols, function(col_name) {
      col_data <- data()[[col_name]]
      
      if (is.numeric(col_data)) {
        plot_ly(x = col_data, type = "histogram")
      } else if (is.factor(col_data)) {
        plot_ly(x = table(col_data), y=levels(col_data), type = "bar")
      } else {
        return(NULL)
      }
    })
    
    subplot(plots, nrows = length(plots))
  })
  
  # Update the choices for response and predictor variables dynamically
  observeEvent(data(), {
    updateSelectInput(inputId = "responseVar",
                      choices = names(data()))
    updateSelectInput(inputId = "predictorVars",
                      choices = names(data()))
  })
  
  # Add a button to trigger regression
  output$regressionButton <- renderUI({
    actionButton("runRegression", "Run Regression")
  })
  
  # Reactive value to store regression results
  regressionResults <- reactiveVal()
  
  # Perform regression on button click
  observeEvent(input$runRegression, {
    req(input$responseVar, input$predictorVars, data())
    
    # Get response and predictor variables
    response <- input$responseVar
    predictors <- input$predictorVars
    
    # Fit the linear model
    model <- lm(as.formula(paste(response, "~", paste(predictors, collapse = "+"))), data = data())
    
    # Store regression results
    regressionResults(model)
  })
  
  # Display regression results
  output$regressionOutput <- renderPrint({
    req(regressionResults())
    summary(regressionResults())
  })
  
  ## display residual plots
  output$residualPlots <- renderPlotly({
    req(regressionResults())
    
    ## standardized residuals using MASS library
    residuals <- stdres(regressionResults())
    ## plotting vs fitted values
    predicted <- predict(regressionResults())
    ## as some data is not complete this is done to get correct 
    ## row names or idUnit to identify observations
    removed_rows <- regressionResults()$na.action
    
    ## todo - correct possible error here if removed rows is empty
    ## it won't work in that case.
    # Get row names, excluding removed rows
    row_names <- rownames(data())[-removed_rows]
    
    lowess_line <- lowess(predicted, residuals)
    
    p <- plot_ly()
    p <- add_trace(p, x = predicted, y = residuals, type = "scatter", mode = "markers",
                   marker = list(color = 'blue'),
                   hoverinfo = 'text',
                   text = paste0("idUnit: ", row_names))
    p <- add_trace(p, x = lowess_line$x, y = lowess_line$y, type = 'scatter', mode = 'lines',
                   line = list(color = 'red', width = 2),
                   legendgroup = "lowess", name = "Lowess Smoother")
    p <- layout(p, title = "Residual Plot",
                xaxis = list(title = "Fitted Values"),
                yaxis = list(title = "Std Residuals"),
                showlegend = TRUE)
    p
  })
  
}

shinyApp(ui = ui, server = server)