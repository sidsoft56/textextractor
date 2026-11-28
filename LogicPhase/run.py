import os
from langchain_community.utilities import SQLDatabase
from langchain_google_genai import ChatGoogleGenerativeAI
from langchain_community.agent_toolkits import create_sql_agent

# 1. Set your Gemini API key
os.environ["GOOGLE_API_KEY"] = "AQ.Ab8RN6Jr6rnfXFZoS8j9jtYQeEFSjTs9bdyqtzAXfH8opAvKCA"

# 2. Connect to your MySQL database
# Format: mysql+pymysql://user:password@host:port/database_name
db_uri = "mysql+pymysql://root:@localhost:3306/ocr_db"
db = SQLDatabase.from_uri(db_uri, include_tables=['extracted_numbers'])

# 3. Initialize Gemini
llm = ChatGoogleGenerativeAI(model="gemini-2.5-flash", temperature=0)

# 4. Create the SQL Agent
agent_executor = create_sql_agent(llm, db=db, verbose=True)

# 5. Ask a question in plain English
response = agent_executor.invoke({"input": "How many rows are in the table, and what is the most recent entry?"})
print(response["output"])
