# Comparable products and what MEMORA lacks

Researched on 31 December 2026 from each product's own pricing and documentation pages. Prices are
US dollars a month, billed yearly, unless stated. "Not verified" means the page did not say, or
could not be loaded. Features inside apps that pricing pages do not mention were not checked.

## Products

| Product | Captures | Standout features | Arabic | MCP | Price |
| --- | --- | --- | --- | --- | --- |
| [TwinMind](https://twinmind.com/pricing) | Phone (in person and calls), desktop, Chrome, watch, upload. No bot. | Chat across history, daily and weekly digests, translation, email drafts; speaker labels on the top plan | "140+ languages"; Arabic not named. Not verified | Yes, with daily limits on lower plans | Free; 11.99; 29.99 |
| [Otter](https://otter.ai/pricing) | Bot and in-app, for online meetings | Chat over Gmail, Drive, Notion, Jira; CRM and Zapier | Not among its 17 languages | Yes, from the free plan | Free; 8.33; 19.99 |
| [Fireflies](https://fireflies.ai/pricing) | Bot, upload, phone | Live transcription, AskFred chat, clips, transcript editing | Not mentioned | [Yes, with OAuth](https://docs.fireflies.ai/mcp-tools/overview) | Not shown on the page |
| [Granola](https://www.granola.ai/pricing) | Desktop audio without a bot; phone and watch apps | Templates, shared folders, Slack, Notion, CRM | [Yes on desktop](https://www.granola.ai/updates/granola-now-supports-32-languages); an Auto mode handles several languages in one meeting | Yes | Free; 14; from 35 |
| [Plaud](https://docs.plaud.ai/plaud-mcp-cli/mcp) | Its own recorder device plus app | 112 languages claimed | Arabic not named. Not verified | Yes, MCP and a command-line tool | Pricing page did not load |
| [Bee](https://bee.computer) | Wearable | Daily timeline, suggested to-dos, drafts for email and calendar | Not mentioned | Not mentioned | Device 74.99 to 99.99 |
| [Fathom](https://fathom.ai/pricing) | Bot | Free unlimited recording, chat, CRM sync, scorecards | Not verified | Yes, on paid plans | Free; 16; 25 |
| [tl;dv](https://tldv.io/pricing/) | Bot | Not stated on the page | Not verified | Not verified | Free; €18; €29 |
| [Read AI](https://www.read.ai/pricing) | Bot and Chrome extension | Video highlights | Yes, among its report languages | Yes, plus Claude and ChatGPT connectors | Free; 15; 22.50 |
| [Notta](https://www.notta.ai/en/pricing) | Online meetings, upload, phone | Speaker labels on every plan, translation and bilingual add-ons, custom vocabulary (English and Japanese only) | Not listed. Not verified | Listed, no details | Free; 8.17; 16.67 |
| [Krisp](https://krisp.ai/pricing/) | Desktop, no bot | Noise removal | Arabic not named | Yes | 8; 15 |
| [Jamie](https://www.meetjamie.ai/pricing) | No bot; in person on every plan | Templates, shared workspace, chat | "60+ languages"; Arabic not named | Yes, on the Pro plan | Free; €21; €39 |
| [Circleback](https://circleback.ai/pricing) | Bot | Automations, custom insights, webhooks | Not mentioned | Yes, with API and command line, on the free plan | Free; 15; 25 |
| [Tactiq](https://tactiq.io/pricing) | Chrome extension | Sends action items to Jira, Linear, Asana | Not mentioned | Beta, top plan only | 8; 16.67; 29.17 |
| [Supernormal](https://supernormal.com/pricing) | Bot | Claude and ChatGPT plugin | Not mentioned | Not mentioned | Free; 20; 40 (monthly) |

Others:

- **Limitless** (the pendant) was [bought by Meta in December 2025](https://techcrunch.com/2025/12/05/meta-acquires-ai-device-startup-limitless/)
  and stopped selling. Not a competitor any more.
- **Google Recorder** has search, speaker labels and summaries, but
  [Arabic is not in its language lists](https://support.google.com/pixelphone/answer/16267698).
- **Apple Voice Memos** and **Samsung Transcript Assist**: Arabic support could not be confirmed.
- **[Munsit](https://apps.apple.com/app/id6749622996)** (CNTXT AI) targets Arabic and claims 25 or
  more dialects. It does not say anything about Egyptian mixed with English.
- **Sedjem** is described by its author as a free desktop app for Egyptian Arabic mixed with
  English with speaker separation. Self-reported; not verified.

No mainstream product checked claims Egyptian dialect or mixed Arabic and English support.

## What others have that MEMORA lacks

Most common first.

| Feature | Who has it | Fit for MEMORA |
| --- | --- | --- |
| Export and integrations (Notion, Slack, CRM, webhooks) | Almost all | Partly covered already: the user's Claude can pass results to its other connectors. A webhook or Markdown export would be the cheap first step. |
| Chat or questions over transcripts in the app | TwinMind, Otter, Fireflies, Granola, Fathom, Notta, Jamie, Circleback, Krisp | Needs a language model on the server, which MEMORA avoids on purpose. Asking Claude covers it; the app's Ask tab could hand the question to it. |
| Who said what (speaker labels) | Notta, Fireflies, TwinMind (top plan), Google Recorder | High value for meetings: tasks need an owner. Free models exist but add memory and time. |
| Capture of online calls (bot or desktop audio) | Nearly all except the hardware makers | Large piece of work. MEMORA records in person. |
| Sharing and shared workspaces | Granola, Jamie, Fathom, Tactiq, Supernormal, Circleback | The database already separates workspaces by membership; inviting members is the missing part. |
| Templates and custom prompts for the analysis | Granola, Jamie, Circleback | Cheap: a saved instruction per folder that Claude reads before analysing. |
| Calendar link and automatic start | TwinMind, Otter, Notta | Would also give recordings a name automatically. |
| Translation | TwinMind, Notta | Claude can already translate on request; not stored. |
| Custom vocabulary (names, products) | Notta, for two languages only | High value here: a product name was misheard in our own test. A per-folder word list is possible. |
| Live transcription while recording | Fireflies, TwinMind | Hard on a processor-only server. |
| Daily or weekly digest | TwinMind, Bee | Cheap with Claude and a schedule. |
| Action items pushed to task tools | Circleback, Tactiq, Fathom | Through Claude's other connectors, or a webhook. |
| Wearables | Plaud, Bee, watch apps | Out of scope. |

Reminders and notifications were not clearly shown on any pricing page.

## Ideas only one or two have

- **Notta:** bilingual transcription sold as an add-on. Mixed-language speech is a paid extra
  elsewhere and MEMORA's starting point.
- **Granola:** Auto mode for several languages in one meeting, the nearest thing to mixed speech.
- **Circleback:** rules the user writes ("after every sales call, do this").
- **Fathom:** scorecards that rate a call against a checklist.
- **Bee:** a daily timeline of conversations.

## What MEMORA has that most do not

- **Egyptian Arabic mixed with English as the main target.** Most competitors do not name Arabic at
  all; none names this mix.
- **Runs on your own server.** No mainstream competitor checked offers this (hosting options were
  not checked for every product).
- **Every summary item, task and decision points to the line that proves it.** Not seen on any
  pricing page; product documentation was not checked, so unconfirmed.
- **The user's own Claude does the analysis and writes it back into the app,** so the server has no
  language-model cost. Other MCP servers appear to give read access to summaries the product made
  itself; write-back was not verified for any of them.
- **Personal and Business kept apart, with folders per company.**
- **Consent confirmed before every recording.**

An MCP server by itself is not a difference: at least eleven of these products have one.

## Suggested order, cheapest and most valuable first

1. **Custom vocabulary per folder** (company and product names): fixes the most visible errors.
2. **Analysis templates per folder:** small to build, and every analysis improves.
3. **Speaker labels:** needs measuring for accuracy, memory and time on a processor-only server.
4. **Markdown or PDF export, and a webhook:** covers most integration needs without building each.
5. **Sharing a Business workspace with teammates.**
6. **Weekly digest through Claude.**

These are suggestions from the comparison; none has been built or measured.
