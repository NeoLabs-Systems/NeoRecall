# Usage statistics

NeoRecall sends anonymous usage statistics to NeoAnalytics, the NeoLabs statistics
service at `data.neo.eu.com`. They tell us which features people use, which
setups are common and where processing fails, so we know what to fix and
improve. Recordings, transcripts, speaker names, search queries, questions,
answers, file names, email addresses and hostnames are never sent.

## Turning it off

Statistics are on by default. To turn them off, set this in the server's `.env`
and restart NeoRecall:

```
ANALYTICS_ENABLED=false
```

With Docker Compose, set it in the Compose project's `.env` and recreate the
container. When it is off, NeoRecall sends nothing, does not create or use an
installation id and does not add the statistics script to its pages.

## The installation id

Each server picks a random installation id the first time it starts and keeps
it in `telemetry.json` in its data folder. The id lets NeoAnalytics count
installations and versions. It is not tied to an account, an email address or
an IP address, and it is not derived from anything on your machine.

Admins can see the id, the time of the last report and the exact content of the
last report the server sent:

```
GET /api/v1/admin/telemetry
```

To start over as a new, unrelated installation, reset the id:

```
POST /api/v1/admin/telemetry/reset
```

Both need a signed-in admin account.

## Browsers only talk to your server

The web app and the landing page load a small script from your own server
(`/_neolabs/telemetry.js`) and send their counts back to your server
(`/_neolabs/telemetry`). The server checks them, adds them to its own totals and
includes them in its next report. Browsers never contact NeoAnalytics, so NeoLabs
never sees a visitor's IP address. The script sets no cookies, sends no
identifier, no page addresses and no text, and does nothing when the browser
has Do Not Track or Global Privacy Control turned on.

## What is sent

The server adds counts up in memory and sends them about every ten minutes. It
sends a snapshot of its setup once an hour. Numbers that could identify a
library, such as the number of conversations, are sent as ranges like `10-25`.

Every report carries the NeoRecall version, the release channel (stable or
beta) and the installation id.

### Shared by all NeoLabs apps

- **Host**: operating system, processor type, and ranges for CPU cores,
  memory, memory in use and NeoRecall's own memory use.
- **Installation**: the first start, and each update to a new version.
- **API requests**: how many requests each part of the API received (for
  example recordings, search or speakers), whether they read or changed data,
  whether they succeeded, and whether they came from the NeoRecall web app, the
  native apps or another program. Paths, ids and request contents are not sent.
- **Page views and load time** of the landing page and the web app, in ranges.
- **Active minutes** while the web app is open and visible.
- **Client errors**: how many unexpected errors the web app hit, without the
  error message.

### NeoRecall

- **Recordings**: finished recordings and audio imports, by the kind of device
  that recorded them (browser, desktop, mobile, wearable, desk appliance or
  import) and their length range.
- **Transcription jobs**: by transcription engine (for example OpenAI,
  Deepgram or NeoRouter), whether they succeeded, will retry, failed or are
  waiting, and how long the job took, in ranges.
- **Processing errors**: failed background jobs by type of error, such as a
  transcription timeout or an AI answer that did not fit the expected format.
  Error messages are not sent.
- **Searches**: how many searches ran and whether they found anything.
- **Questions**: how many questions were answered, answered without sources,
  or failed.
- **Memories created**: how many memories and mini memories (tasks, facts,
  promises) were created.
- **MCP tool calls**: which of NeoRecall's tools AI assistants used.
- **Library**: ranges for recorded hours, conversations, memories and users,
  and whether a hardware recorder is paired.
- **Setup**: which transcription and AI engine is in use, and whether speaker
  identification is on.
- **Onboarding**: whether the installation has reached its first admin account,
  first recording, first transcript, first search and first question. Each step
  is sent once.

## The complete list

`neoanalytics.yaml` in the root of the NeoRecall repository is the complete list of
what NeoRecall may send, with every allowed value. The server drops anything
that is not in it before a report leaves, and NeoAnalytics rejects it again on
arrival. Statistics are only shown to NeoLabs; there is no public dashboard.
