# Agentic Chatbot (LangGraph + Groq + Streamlit)

A tool-using AI chatbot built with **LangGraph** and **Groq**, with a
**Streamlit** frontend. It can search the web, do math, check stock prices and
weather, answer questions from PDFs you upload, and place (simulated) stock
purchases — with a human-approval step before any purchase executes.

## Features

- **Persistent, multi-thread chat** — conversations are saved to SQLite
  (`SqliteSaver`), with a sidebar to switch between past threads. History
  survives app restarts.
- **Tool-using agent** (LangGraph `chatbot` ⇄ `tools` loop):
  - 🔎 `search_tool` — web search via Tavily
  - 🧮 `Calculator` — sandboxed math evaluation
  - 📈 `get_stock_price` — live quotes via Alpha Vantage
  - 🌤️ `get_current_weather` — via OpenWeatherMap
  - 📄 `rag_tool` — retrieval over PDFs you upload, backed by FAISS
  - 💰 `buy_stock` — simulated stock purchase, **gated by human approval**
- **Upload-driven RAG** — click the `+` icon in the chat input to upload a PDF;
  it's chunked, embedded, and indexed immediately (no restart, no hardcoded file
  path).
- **Human-in-the-loop approval** — any `buy_stock` call pauses the agent
  (`interrupt()`) and shows an Approve/Reject card in the UI before anything
  "executes."
- **Live tool visibility** — the UI shows which tool is being called and its
  result as the agent works, not just the final answer.
- **Caching** — LLM responses (`SQLiteCache`) and tool outputs (`diskcache`,
  short TTLs) are cached locally to cut down on API calls and rate-limit hits.
- **Rate-limit resilience** — Groq 429s are auto-retried for short waits and
  surfaced as a friendly message for longer (e.g. daily-cap) waits, instead of
  crashing.

## Project structure

```
.
├── app.py              # Streamlit UI
├── backend.py           # LangGraph agent, tools, RAG, caching, HITL approval
├── requirements.txt
├── Dockerfile
├── .dockerignore
├── .gitignore
├── chatbot.db            # generated: thread/conversation history (SqliteSaver)
├── llm_cache.db            # generated: cached LLM responses
├── tool_cache/               # generated: cached tool outputs (diskcache)
└── faiss_index/                # generated: PDF embeddings index (built on first upload)
```

## Requirements

- Python 3.11+
- API keys for:
  - [Groq](https://console.groq.com) — `GROQ_API_KEY`
  - [Tavily](https://tavily.com) — `TAVILY_API_KEY`
  - [Alpha Vantage](https://www.alphavantage.co/support/#api-key) —
    `ALPHA_VANTAGE_API_KEY`
  - [OpenWeatherMap](https://openweathermap.org/api) — `OPENWEATHER_API_KEY`

## Environment variables

Create a `.env` file in the project root:

```
GROQ_API_KEY=your_key_here
TAVILY_API_KEY=your_key_here
ALPHA_VANTAGE_API_KEY=your_key_here
OPENWEATHER_API_KEY=your_key_here
```

`.env` is git-ignored — never commit it.

## Running locally

```bash
python -m venv .venv
source .venv/bin/activate   # or .venv\Scripts\activate on Windows

pip install -r requirements.txt
streamlit run app.py
```

Open `http://localhost:8501`.

## Running with Docker (locally)

```bash
docker build -t agentic-chatbot .

docker run -d \
  --name chatbot \
  -p 8501:8501 \
  --env-file .env \
  -v chatbot_db:/app/chatbot.db \
  -v llm_cache:/app/llm_cache.db \
  -v faiss_data:/app/faiss_index \
  -v tool_cache_data:/app/tool_cache \
  agentic-chatbot
```

Open `http://localhost:8501`. The named volumes above persist chat history,
caches, and the RAG index across container restarts.

## Deploying to Render (Docker)

1. Push this repo to GitHub (make sure `.env`, `chatbot.db`, `faiss_index/`,
   `tool_cache/`, and `llm_cache.db` are **not** committed — see `.gitignore`).
2. In the [Render dashboard](https://dashboard.render.com), click **New → Web
   Service**.
3. Connect your GitHub repo and select this project.
4. Set **Language/Environment** to **Docker** — Render will detect and use the
   `Dockerfile` automatically.
5. Under **Environment Variables**, add:
   - `GROQ_API_KEY`
   - `TAVILY_API_KEY`
   - `ALPHA_VANTAGE_API_KEY`
   - `OPENWEATHER_API_KEY`
   - `PORT` = `8501`

   The last one matters: Render expects your app to listen on the port defined
   by its `PORT` variable (default `10000`), but this project's `Dockerfile`
   hardcodes Streamlit to `8501`. Setting `PORT=8501` in Render's dashboard
   tells it to route traffic to the port the container is actually using, with
   no code changes needed.

6. Click **Create Web Service**. Render will build the image and deploy — the
   first build can take several minutes (it installs
   `torch`/`sentence-transformers` for the RAG embeddings).
7. Once live, your app is reachable at
   `https://<your-service-name>.onrender.com`.

### Persistence on Render

By default, Render's filesystem is **ephemeral** — anything written at runtime
(`chatbot.db`, `llm_cache.db`, `faiss_index/`, `tool_cache/`) is wiped on every
redeploy or restart. For a demo, this is usually fine. If you want chat history
and uploaded PDFs to survive restarts:

- Add a [Render Disk](https://render.com/docs/disks) (persistent volume,
  available on paid plans), mounted at e.g. `/app/data`.
- Update the paths in `backend.py` (`chatbot.db`, `faiss_index`, `tool_cache`,
  `llm_cache.db`) to live under that mount point.

### Free tier notes

- Render's free web services **spin down after inactivity** and take ~30-60s to
  cold-start on the next request — the first message after idle time will be
  slow.
- Groq's free tier has its own token-per-minute/day limits (see `backend.py`'s
  rate-limit handling) — heavy or concurrent use may hit these regardless of
  Render's own limits.

## Usage notes

- **Uploading a PDF**: click the `+` icon in the chat input, attach a PDF.
  You'll see an indexing confirmation before asking questions about it.
- **Buying stock**: asking the assistant to "buy N shares of X" triggers a tool
  call that pauses for your approval — you'll see an Approve/Reject card before
  anything happens. This is a **simulated** order; no real trade is placed (see
  `buy_stock` in `backend.py` if you want to wire in a real brokerage API).
- **Switching threads**: use the sidebar to start a new chat or resume a past
  one; each thread has independent history.

## License

See [`LICENSE`](./LICENSE).
