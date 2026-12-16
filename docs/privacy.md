# GridShift privacy policy

Last updated: 17 December 2026

GridShift is a student project that plans a day of work around power cuts. It runs as a website (https://gridshift.indexd.app), a WhatsApp and Telegram chat bot, and a phone agent. This page explains what each one keeps and why.

## The website

- Your tasks, outage windows and plan are saved **in your own browser** (IndexedDB). They are not sent to us unless you ask for a plan.
- When you optimize, evaluate or replan, the workflow you entered is sent to the GridShift scheduler on AWS (Mumbai region) to be solved. Results may be cached for up to 12 hours, keyed by a hash of the request, so an identical request is answered faster. The request itself is not stored in readable form.
- Outage report files you import (CSV) are read in your browser. Only the resulting hour-of-day pattern is kept, and only on your device.
- There are no accounts, no advertising and no analytics trackers.

## The WhatsApp and Telegram bot

- To answer you, the bot receives the messages you send it and your chat identifier from WhatsApp (Meta) or Telegram. On WhatsApp that identifier can be your phone number.
- It stores your workspace (tasks, outage windows, the latest plan, and any files you import) in an encrypted database on AWS so it is there next time you write. Messages waiting to be processed or sent are held briefly in encrypted queues.
- The contents of your messages and your workspace are not written to logs.
- Send `delete workspace` and then `confirm delete` to remove your workspace and its chat links. Send `export` at any time to get a copy.
- Messages travel through WhatsApp or Telegram, so their own privacy policies also apply.

## The phone agent

- Calls are handled by Sarvam AI, which processes the speech and keeps its own call records under its policies.
- GridShift stores the day's plan for up to 48 hours and does not store phone numbers. API keys and phone numbers are never logged.

## What we do not do

We do not sell or share your data, use it for advertising, or combine it with other sources. Data is used only to run the features above.

## Contact

Questions or deletion requests: open an issue at https://github.com/dumbly-smart/gridshift/issues, or send `delete workspace` to the bot.
