"""Lesson 9: the same RAG chain, written with LangChain.

    pip install -r python/requirements.txt
    python python/09_rag_langchain.py "My machine shows E-27. What should I do?"

Before the first run, follow python/00_service_user.sql to get SNOWFLAKE_ACCOUNT_URL and SNOWFLAKE_PAT.
"""
import os
import sys

import requests
from langchain_anthropic import ChatAnthropic
from langchain_core.output_parsers import StrOutputParser
from langchain_core.prompts import ChatPromptTemplate
from langchain_core.runnables import RunnableLambda, RunnablePassthrough

ACCOUNT_URL = os.environ["SNOWFLAKE_ACCOUNT_URL"].rstrip("/")
TOKEN = os.environ["SNOWFLAKE_PAT"]
SEARCH_URL = f"{ACCOUNT_URL}/api/v2/databases/BREWNEST_DB/schemas/RAG/cortex-search-services/HELP_SEARCH:query"


def search_docs(question):
    """RETRIEVER: ask the Cortex Search service for the four best chunks."""
    response = requests.post(
        SEARCH_URL,
        headers={"Authorization": f"Bearer {TOKEN}", "Content-Type": "application/json"},
        json={"query": question, "columns": ["CHUNK_TEXT", "SOURCE_FILE"], "limit": 4},
        timeout=30,
    )
    response.raise_for_status()
    return response.json()["results"]


def join_chunks(chunks):
    return "\n\n".join(f"[{c['SOURCE_FILE']}]\n{c['CHUNK_TEXT']}" for c in chunks)


prompt = ChatPromptTemplate.from_messages([
    ("system", "You are the BrewNest support assistant. Answer in at most three sentences, "
               "using only these documents:\n\n{documents}"),
    ("human", "{question}"),
])

# The model runs inside Snowflake. LangChain talks to it as if it were the Anthropic service.
model = ChatAnthropic(
    model="claude-haiku-4-5",
    anthropic_api_url=f"{ACCOUNT_URL}/api/v2/cortex",
    anthropic_api_key="not-used",
    default_headers={"Authorization": f"Bearer {TOKEN}"},
    max_tokens=500,
)

# Read the pipe | as "then": retrieve, then fill the prompt, then ask the model, then take the text.
chain = (
    {"documents": RunnableLambda(search_docs) | join_chunks, "question": RunnablePassthrough()}
    | prompt
    | model
    | StrOutputParser()
)

if __name__ == "__main__":
    question = " ".join(sys.argv[1:]) or "My machine shows E-27. What should I do first?"
    print(chain.invoke(question))
