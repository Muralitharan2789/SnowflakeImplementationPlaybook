"""Lesson 19: a small chat app for the BrewNest help desk.

On your computer:   streamlit run app/streamlit_app.py      (uses your default Snowflake connection)
In Snowflake:       see part-d-production/19-give-it-to-users.sql
"""
import json

import streamlit as st

AGENT = "BREWNEST_DB.AGENTS.BREWNEST_ROUTER"
EXAMPLES = ["Can I still return order O-5001?", "My machine shows E-27.", "Is order O-5002 under warranty?"]


def build_request(question, thread_id=None, parent_id=None):
    """Return the JSON text for one question. A thread lets the agent remember the conversation."""
    body = {"messages": [{"role": "user", "content": [{"type": "text", "text": question}]}]}
    if thread_id is not None and parent_id is not None:
        body.update(thread_id=thread_id, parent_message_id=parent_id)
    return json.dumps(body)


def read_response(raw):
    """Return (answer, thread_id, message_id) from the agent's JSON text."""
    response = json.loads(raw)
    texts = [c["text"] for c in response.get("content", []) if c.get("type") == "text" and c.get("text")]
    meta = response.get("metadata", {})
    return "\n\n".join(texts), meta.get("thread_id"), meta.get("assistant_message_id")


def ask(session, question):
    state = st.session_state
    raw = session.sql(
        "SELECT SNOWFLAKE.CORTEX.DATA_AGENT_RUN(?, ?, TRUE)",
        params=[AGENT, build_request(question, state.thread_id, state.parent_id)],
    ).collect()[0][0]
    answer, thread_id, message_id = read_response(raw)
    state.thread_id = thread_id or state.thread_id
    state.parent_id = message_id or state.parent_id
    return answer or "I could not answer this. Please try again, or contact support."


def save_feedback(session, question, answer, helpful):
    session.sql(
        "INSERT INTO BREWNEST_DB.APP.FEEDBACK (QUESTION, ANSWER, IS_HELPFUL) VALUES (?, ?, ?)",
        params=[question, answer, helpful],
    ).collect()


def start_new_chat():
    st.session_state.update(messages=[], thread_id=None, parent_id=None)


def main():
    st.set_page_config(page_title="BrewNest Help Desk", page_icon="☕")
    st.title("☕ BrewNest Help Desk")
    st.caption("This is an AI assistant. It can make mistakes. Do not share passwords or card numbers.")
    session = st.connection("snowflake").session()

    if "messages" not in st.session_state:
        start_new_chat()
    st.sidebar.button("New chat", on_click=start_new_chat)
    st.sidebar.write("Try one of these:")
    clicked = next((e for e in EXAMPLES if st.sidebar.button(e)), None)

    for message in st.session_state.messages:
        st.chat_message(message["role"]).write(message["text"])

    question = st.chat_input("Ask about your order or your machine") or clicked
    if question:
        st.session_state.messages.append({"role": "user", "text": question})
        st.chat_message("user").write(question)
        with st.chat_message("assistant"), st.spinner("Looking that up..."):
            try:
                answer = ask(session, question)
            except Exception as error:                # show a calm message, keep the details in the log
                print("Agent call failed:", error)
                answer = "Something went wrong. Please try again in a minute."
            st.write(answer)
        st.session_state.messages.append({"role": "assistant", "text": answer})

    if len(st.session_state.messages) >= 2:
        last_question, last_answer = (m["text"] for m in st.session_state.messages[-2:])
        rating = st.feedback("thumbs", key=f"rating_{len(st.session_state.messages)}")
        saved_key = f"saved_{len(st.session_state.messages)}"
        if rating is not None and st.session_state.get(saved_key) != rating:
            save_feedback(session, last_question, last_answer, rating == 1)
            st.session_state[saved_key] = rating
            st.toast("Thank you!")


if __name__ == "__main__":
    main()
