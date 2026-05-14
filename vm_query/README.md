# Query App Notes for VM  
- The function cosmos_login in the 00_cosmosDB_utilities.R uses an argument Trusted connection. Currently it is set to True as otherwise the connection to DB doesnt happen. The username and pw information are ignored even if you put random stuff there. Not sure how this will work on VM, we need to address this argument for deployed version.  
- The query_ui and query_server apps currently use a login box for credentials. This will need to be changed to use a service account perhaps.
