# Khebra

**Capturing practitioner expertise with conversational AI.**

Khebra (Arabic for *"expertise"*) is a pair of Telegram bots, built on n8n, that save the practical know-how of experienced practitioners before it is lost.

| Bot | What it does |
|---|---|
| **Khebra** (the interviewer) | An expert talks by voice or text in everyday Egyptian Arabic. The bot runs an adaptive interview, one question at a time. It asks about steps, quantities, timings, exceptions, common mistakes and the reasons behind them. When the expert is done, it writes a structured step-by-step guide and indexes it for search. |
| **Ask Khebra** (the assistant) | A learner names an expert and a topic, then asks questions. Every answer comes only from that expert's recorded words, using retrieval-augmented generation (RAG). If the expert never covered a point, the bot says so instead of guessing. |

The list of experts is private. A learner can only reach an expertise by naming both the expert and the topic.

---

## Architecture

```mermaid
flowchart LR
    U[Telegram users] <--> T[Telegram Bot API]
    T -- webhook --> N[ngrok static domain]
    N --> W[n8n<br/>Expert Bot + Ask Bot]
    W <--> P[(PostgreSQL 16<br/>+ pgvector)]
    W <--> G[Groq<br/>gpt-oss-120b / 20b<br/>Whisper large-v3]
    W <--> E[Google Gemini<br/>embeddings]
```

| Component | Role |
|---|---|
| **n8n 2.48.7** | Workflow engine that runs both bots |
| **PostgreSQL 16 + pgvector** | Conversation state, expertise records, interview memory and vector search |
| **Groq `openai/gpt-oss-120b`** | Interview, guide writing, expertise matching and answers |
| **Groq `openai/gpt-oss-20b`** | Name, topic and description extraction (has its own rate limit) |
| **Groq `whisper-large-v3`** | Arabic speech-to-text for voice notes |
| **Google Gemini** | Text embeddings for semantic search |
| **ngrok** | Gives Telegram a fixed public HTTPS address for the webhooks |
| **Docker Compose** | Runs n8n, PostgreSQL and ngrok together |

## How it works

**Interviewer flow:** `/start` → name → topic → interview with memory → `/done` (or "I'm done") → structured guide → saved and embedded.

**Assistant flow:** expert name + topic → private catalogue match (with Arabic letter normalisation) → questions answered from that expertise only.

Every message loads the user's stage from the `user_state` table, so each bot knows where the conversation stands. Interview memory and vectors are keyed on the expertise ID, so different experts and topics never mix.

| Command | Bot | Effect |
|---|---|---|
| `/start` | both | Start over |
| `/new` | Khebra | Document a new topic with the same name |
| `/done` | Khebra | Finish the interview and generate the guide |
| `/change` | Ask Khebra | Switch to another expertise |

Both bots accept text and voice. Other message types (stickers, photos, files) get a polite reply.

## Languages used

| Language | Where |
|---|---|
| JavaScript | n8n expressions, the Code node, HTML escaping, Arabic letter normalisation |
| SQL | All database nodes; pgvector for semantic search |
| JSON | Workflow definitions and structured model output |
| YAML | `docker-compose.yml` |
| Egyptian Arabic | Prompts and bot messages, since the bots talk to their users in Arabic |

## Repository structure

```
.
├── docker-compose.yml       # n8n + PostgreSQL (pgvector) + ngrok
├── .env.example             # environment variables to copy into .env
├── database/
│   └── schema.sql           # application tables, loaded on first start
└── workflows/
    ├── expert-bot.json      # Khebra: the interviewer
    └── ask-bot.json         # Ask Khebra: the assistant
```

## Setup

### Prerequisites

- Docker Desktop (or Docker Engine with Compose)
- Two Telegram bots created with [@BotFather](https://t.me/BotFather)
- A [Groq](https://console.groq.com) API key
- A [Google AI Studio](https://aistudio.google.com) API key (for embeddings)
- An [ngrok](https://ngrok.com) account with a free static domain

### 1. Configure and start

```bash
cp .env.example .env      # then fill in your values
docker compose up -d
```

On the first start, PostgreSQL creates the tables from `database/schema.sql`. Open n8n at <http://localhost:5678> and create the owner account.

### 2. Create the credentials in n8n

| Credential type | Name used in the workflows | Value |
|---|---|---|
| Telegram API | `Telegram account` | Interviewer bot token |
| Telegram API | `Ask Bot Telegram` | Assistant bot token |
| Groq API | `Groq account` | Groq API key |
| Header Auth | `Groq` | Name `Authorization`, value `Bearer <Groq API key>` |
| Google Gemini (PaLM) API | `Google Gemini(PaLM) Api account` | Google AI Studio key |
| Postgres | `Postgres account` | Host `postgres`, port `5432`, plus the database, user and password from `.env` |

### 3. Import and publish the workflows

1. In n8n, choose **Create workflow → Import from file** and import `workflows/expert-bot.json`. Then do the same for `workflows/ask-bot.json`.
2. Open every node that shows a credential warning and select the matching credential from the table above.
3. In `expert-bot.json`, the **Send Summary** node links to the assistant bot's username. Change it to your own assistant bot.
4. Click **Publish** on both workflows. n8n registers the Telegram webhooks through your ngrok domain.

Send `/start` to each bot to test.

### Daily use

```bash
docker compose up -d      # start
docker compose ps         # all services Up, postgres healthy
docker compose down       # stop
```

Only one machine should run the stack at a time. Each Telegram bot can have only one webhook, and the ngrok domain can only be online in one place.

## Data model

| Table | Purpose |
|---|---|
| `user_state` | Stage of each user in each bot |
| `knowledge` | One row per expertise: expert, topic, guide (`sop`), search description (`summary`), status |
| `n8n_chat_histories` | Interview memory, one session per expertise (`knowledge_<id>`) |
| `n8n_vectors` | Embedded guide chunks with `knowledge_id` in the metadata |

## Results

| Step | Before | After |
|---|---|---|
| Interview reply | 12.3 s average (up to 109 s) | ~1.8 s |
| Voice note to text | 10.5 s | ~0.7 s |
| Finding the requested expertise | 18.4 s | ~2.5 s |
| Answering a question | 10.6 s | ~2.3 s |

More than 20 problems were solved along the way, including API quota limits, Telegram connection drops, unsupported message types and Arabic name spelling variants.

## Limitations

- **Free-tier limits:** Groq's free tier is about 1,000 requests per day and 8,000 tokens per minute per model.
- **No follow-up memory in the assistant:** each question is answered on its own.
- **Voice quality:** recognition accuracy depends on how clear the recording is.

## Author

Built by **Aya**.
