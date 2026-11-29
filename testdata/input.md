# Proposal: Move Kelpline Notes sync from whole-note uploads to an operation log

**Date** 2026-10-28  
**Scope** The sync service and the browser client of Kelpline Notes  
**Baseline** `kelpline-sync-design.md` (revision of 2026-10-28, including section 3.4, "What the snapshot upload is responsible for")  
**Status** Design change proposal. The operation log has not been implemented, measured, or run against production data.

## 1. Summary

This proposal changes how Kelpline Notes keeps a note in step between the devices of one person and the people a note is shared with. Today, **every save uploads the whole note as a JSON snapshot, and the server keeps the most recent snapshot that arrived**. After the change, **every edit is recorded as a small operation (insert a block, update its text, move it, delete it), the server appends the operations to a log in SQLite, and every device rebuilds the note by applying the log in a fixed order**. The editor, the storage tiers, the way notes are shared, and the way people sign in stay as they are.

The target architecture is **Node.js 22 + a small HTTP router of our own + SQLite in WAL mode on the server, IndexedDB + a sync worker in the browser, and newline-delimited JSON (`application/x-ndjson`) between them**, with an optional Server-Sent Events stream for devices that want to hear about remote edits as soon as they happen. We do not adopt a general-purpose CRDT framework, a hosted sync service, or WebSockets in this change, and section 4 explains why.

The operation log is not a new feature that users will see. It is a change of the unit we store and send: from "the note as it looked when the last device saved it" to "the edits that every device made, in an order everyone agrees on". The most visible effect should be that **an edit made offline on one device is no longer silently overwritten by a later save from another device**, which is the most common complaint in the support queue and the reason for this proposal.

The proposal sets out the common mechanism of the sync service, and it does not force every kind of note onto it at once. The three storage tiers, `local`, `shared` and `archived`, stay; attachments keep their own upload path; and notes that nobody has edited for a long time keep their snapshots until they are opened again. The migration is done in four phases, each with its own acceptance tests.

## 2. Why change

### 2.1. The last snapshot wins, and the lost edits are invisible

The current design treats a note as one document. The editor keeps the whole note in memory, and on every save (after 2 seconds without typing, or when the tab is hidden) the client sends the full JSON of the note to `PUT /notes/:id`. The server compares the `updatedAt` of the request with the one it has, keeps whichever is newer, and answers with the snapshot it kept. When two devices edit the same note while one of them is offline, the device that comes back online later sends a snapshot that does not contain the other device's edits, and because its clock says it is newer, those edits disappear. Nothing in the interface tells the person that this happened; they find out days later, when a paragraph they remember writing is no longer there.

We have tried to patch this inside the snapshot model twice: first with a dialog before saves that would remove several blocks, which people dismissed without reading, and then by keeping the last ten snapshots so support could restore a lost paragraph by hand. The point of this proposal is not that "an operation log is always better" as a general claim, but that **the unit we store should be the unit that people change**, so that two edits to different blocks never compete with each other at all. Whether the log costs more CPU, memory or storage than snapshots must be measured in the proof of concept, not assumed.

### 2.2. Snapshots grow with the note, not with the edit

A typical active note in our sample is about 14 KB of JSON, and the largest notes that people keep open all day (meeting logs, reading lists, journals) are over 400 KB. Because every save sends the whole note, typing one word in a large journal uploads 400 KB. On the server, every save rewrites the row of the note, so the SQLite file and its write-ahead log grow with the size of the notes multiplied by the number of saves, and the nightly backup copies all of it.

With an operation log, the size of a save is the size of what changed: a typical operation is between 80 and 200 bytes, and a burst of typing that the editor groups into one operation is rarely over 1 KB. The server appends rows instead of rewriting them, and it can compact the log of a note into a fresh snapshot when the log grows past a limit, which keeps both the upload size and the amount of work on the server proportional to the edits rather than to the notes.

### 2.3. Sharing needs an order that everyone agrees on

Shared notes make the problem worse. When three people edit a shared note, the snapshot model decides which of their saves survives by comparing the clocks of three different devices, and those clocks can be minutes apart. Whichever save the server happens to receive last still wins, and everything the others typed in the meantime is lost.

An operation log gives every edit a position in one sequence that the server assigns, and every device applies the edits in that order. This is not the same as making the server the editor: the server never looks inside a block's text, never merges two edits into one, and never decides what a note should contain. It only gives each operation a sequence number, stores it, and hands the operations to any device that asks for the ones after a given number. The rules that turn the sequence into a note live in one shared TypeScript module that the server and the client both run, so they cannot disagree.

## 3. Responsibilities before and after

| Area | Current | Proposed |
|---|---|---|
| Unit of storage | The whole note as JSON | **One operation per edit**, appended to `oplog` |
| Order of edits | `updatedAt` from the device clock | **A sequence number assigned by the server** |
| Concurrent edits | The last save wins | Both are kept; edits to the same block follow fixed rules |
| Upload size | Size of the note | **Size of the change**, usually under 1 KB |
| Offline edits | Kept in memory, sent as a snapshot | **Queued in IndexedDB** and pushed when online |
| Reading a note | `GET /notes/:id` returns the snapshot | A snapshot plus the operations after it |
| Live updates | Polling every 30 seconds | Pulling after a push, **optional SSE** for open notes |
| Compaction | Not needed | A background job folds old operations into a snapshot |
| `local` tier | Kept only on the device | **Unchanged**. Operations never leave the device |
| `shared` tier | Snapshot per note on the server | **Operation log per note** on the server |
| `archived` tier | Read-only snapshot | **Unchanged**. Unarchiving starts a new log |
| Tooling | Node.js 22, esbuild, Vitest | **Unchanged**. Adds property tests for the merge rules |
| Attachments | Uploaded by content hash | **Unchanged**. Operations refer to the hash |

### Architecture

```text
Developer laptops / CI runners
  npm ci → pinned Node.js 22 → tsc / Vitest / ESLint / Prettier
                              │
                     esbuild bundle (server)
                              │
                   kelpline-server (Node.js 22, one process)
                              │
            router + middleware (auth, request id, limits)
             ├─ GET  /notes/:id        → snapshot from SQLite
             ├─ GET  /notes/:id/blocks → block history for restores
             ├─ POST /sync/push        → append ops → oplog table
             └─ GET  /sync/pull?after= → ops after a sequence number
                              └─ GET /sync/stream (SSE, optional)
                                          │
Browser / desktop shell                   │
  ├─ editor turns keystrokes into ops     │
  ├─ sync worker pushes and pulls ←───────┘
  │      └─ applies remote ops in sequence order
  └─ IndexedDB keeps the queue and a local snapshot
```

## 4. Why not a general-purpose CRDT framework

The obvious alternative is to adopt one of the general-purpose CRDT frameworks and let it own the document model. These frameworks are well tested, they handle text inside a block character by character, and several of them come with their own sync protocol and storage adapters. For a collaborative editor in which several people type into the same sentence at the same moment, that would be the right choice. Kelpline Notes is not that editor: our measurements of shared notes show that two people edit the same block within the same minute in fewer than 0.3% of sessions, and most of those are one person on two devices.

A framework would also replace the document model that the editor, the search index, the export to Markdown and the importers all read. Each of these would have to learn the framework's types, and the documents would be stored in a binary format that we cannot inspect with the SQLite command line during an incident. We therefore **keep our block model and define a handful of operations on it ourselves**, as plain TypeScript types that every part of the code can read.

The price must be stated as well. Operations on whole blocks mean that two people who edit the same block at the same time do not get a character-level merge: the later operation in the sequence replaces the text of the block, and the earlier text is kept in the block's history so that the editor can offer to restore it. We accept this for now because it matches how the editor already saves a block, and because the operation format leaves room for a finer-grained text operation later without changing the log or the protocol.

```ts
export type NoteId = string

export interface InsertOp {
  kind: 'insert'
  note: NoteId
  after: string | null // id of the block this one follows
  block: { id: string; text: string }
}

export interface DeleteOp {
  kind: 'delete'
  note: NoteId
  block: string
}

export type Op = (InsertOp | DeleteOp) & {
  device: string
  clock: number // Lamport clock, starts at 1 on every new device
  seq?: number // assigned by the server when committed
}

export const compareOps = (a: Op, b: Op) =>
  a.clock - b.clock || a.device.localeCompare(b.device)
```

The full module also defines `update` and `move`, which follow the same shape. The ordering function is used only on the device, to order operations that the server has not numbered yet; once an operation has a `seq`, that number alone decides its place.

## 5. Replacing snapshot saves with a push and pull protocol

### 5.1. Why the order of operations matters

Suppose a person edits a note on a laptop while their phone is offline, and later deletes a block on the phone. If the laptop inserts block B1 after block A, and the phone deletes A, the result depends on the order: applying the insert first leaves B1 in the note after A is removed, while applying the delete first means the insert refers to a block that no longer exists. Both devices must reach the same note, so both must apply the same operations in the same order and resolve a missing reference in the same way. Our rule is that **an insert whose `after` block is gone is placed after the nearest earlier block that still exists**, and the shared module is the only place where that rule is written.

```text
t=0      laptop: insert B1 after A (clock 7)   phone: offline
t=40s    phone:  delete A (clock 5), queued
t=90s    phone online → push [delete A] → seq 118
t=91s    laptop pull → applies seq 118 → B1 kept, A gone
```

In the snapshot model, the phone's save at t=90s would have replaced the laptop's note and B1 would be gone. With the log, B1 survives because the phone never sends the note, only the deletion of A.

### 5.2. Push and pull, not a replicated database

**An operation log does not require a replicated database or a peer-to-peer protocol.** We could replicate SQLite to every device, run a consensus protocol between devices, or let devices exchange operations directly. We choose the simplest arrangement that gives one order: devices push their operations to one server, the server assigns sequence numbers in the order it commits them, and devices pull the operations after the last number they have seen. The server is already the place where sharing and access are decided, so it is also the natural place to decide the order.

So the precise statement is: "**every device must apply the same operations in the same order, and in this proposal the server's sequence number provides that order**".

Pulling on a timer is slow for a note that someone is looking at. A device that has a note open can ask for an SSE stream on `/sync/stream`, and the server then sends a short notice whenever a new operation for that note is committed. The notice carries only the new sequence number, and the device still pulls the operations with an ordinary request, so there is only one code path that applies remote edits.

### 5.3. The flow of one sync round

1. The editor turns a change into one or more operations and writes them to the `pending` store in IndexedDB, in the same transaction that updates the local snapshot.
2. The sync worker reads the pending operations in order, joins them as newline-delimited JSON, and sends them to `POST /sync/push` with the session cookie.
3. The server checks that the person may edit each note, appends the operations to `oplog` in one SQLite transaction, and assigns their sequence numbers.
4. When the push succeeds, the worker marks the operations as sent. If it fails, they stay pending and are sent again with the next round; the server ignores duplicates by `(device, clock)`.
5. The worker asks `GET /sync/pull?after=N` for operations it has not seen, applies them to the local snapshot in sequence order, and stores the highest number it applied.
6. If the server answers that a note was compacted past `N`, the worker downloads the new snapshot and continues from the sequence number it carries.

```text
POST /sync/push HTTP/1.1
Content-Type: application/x-ndjson

{"kind":"delete","note":"n42","block":"b3","device":"d7","clock":13}
{"kind":"delete","note":"n42","block":"b5","device":"d7","clock":14}
```

### 5.4. Costs on the network and in operations

- A device now makes two requests per sync round instead of one, plus an optional long-lived stream for each open note. With HTTP/2 this costs little, but the request rate on the server goes up, and the rate limits in the middleware must count pushes and pulls separately.
- The log must be compacted, or reading a note that has been edited for years would mean replaying all of its operations. Compaction is a new background job with its own failure modes, and it must never run at the same time as a push to the same note.
- Duplicate pushes are expected, not exceptional. The unique index on `(device, clock)` makes them harmless, but every handler that reads the log must be written with that in mind.
- A device that was offline for a long time may pull thousands of operations at once. The pull endpoint returns at most 1,000 operations per request and tells the device to ask again.

## 6. The three storage tiers stay

### `local`

Notes in the `local` tier never leave the device, and this does not change. They use the same operations as shared notes, but the operations go straight from the `pending` store into the local snapshot and are never pushed. Using one model for both tiers means that moving a note from `local` to `shared` is only a matter of pushing the snapshot as the first operation of a new log.

### `shared`

Notes in the `shared` tier are the ones this proposal is about. Each has a snapshot (possibly empty) and an operation log on the server. Access is checked per note on every push and pull, exactly as it is checked for `PUT /notes/:id` today.

- The server keeps the last 30 days of operations after a compaction, so that a device that was offline for a few weeks can still catch up without downloading the snapshot again.
- A note whose log is over 5,000 operations or 2 MB is compacted on the next quiet minute, whichever limit comes first.
- Sharing a note with a new person sends them the latest snapshot and then the operations after it, never the whole history.

### `archived`

Archived notes are read-only snapshots, as they are now. Unarchiving a note writes its snapshot as the first entry of a new log, so archived notes cost nothing in the log until someone opens them again. The export to Markdown reads the snapshot and does not need to know about operations at all.

## 7. Why the server keeps its own small router

The server today is a single `createServer` handler with a `switch` over the path, which was enough while there were six routes. The sync endpoints add three more, and each of them needs authentication, a request id for the logs, a body size limit, and a consistent error format. For nine routes, a web framework would bring more configuration than it removes. Instead we keep a small router of our own: about 120 lines, a list of routes with their methods, and middleware functions that run in the order they are listed.

The core of the push handler is shown below. It reads the body, splits it into lines, parses each line as one operation, and appends them in one transaction. The real handler also enforces the body size limit, checks access per note, and returns the assigned sequence numbers, which are left out here to keep the example short.

```ts
import type { IncomingMessage, ServerResponse } from 'node:http'
import { DatabaseSync } from 'node:sqlite'
import { compareOps, type Op } from './ops.js'

const db = new DatabaseSync('kelpline.db')
const insert = db.prepare('INSERT INTO oplog (note, body) VALUES (?, ?)')

async function readOps(req: IncomingMessage) {
  let text = ''
  for await (const chunk of req) {
    text += chunk
  }
  return text.split(/\r?\n/).filter(Boolean).map((l) => JSON.parse(l) as Op)
}

export async function handlePush(req: IncomingMessage, res: ServerResponse) {
  try {
    const ops = (await readOps(req)).sort(compareOps)
    db.exec('BEGIN')
    for (const op of ops) insert.run(op.note, JSON.stringify(op))
    db.exec('COMMIT')
    res.writeHead(204).end()
  } catch (err) {
    if (db.isTransaction) db.exec('ROLLBACK')
    res.writeHead(400, { 'Content-Type': 'text/plain' }).end(String(err))
  }
}
```

- **Order of middleware.** Request id first, then authentication, then the body size limit, then the route. Errors thrown by any of them reach one error handler that writes a JSON body with a stable code.
- **Transactions.** The `node:sqlite` module is synchronous, so one push is one transaction from `BEGIN` to `COMMIT` without other requests in between. The handler never awaits inside a transaction.
- **WAL mode.** Readers do not block the writer, so pulls and snapshot reads continue while a push is being committed. Checkpoints run from the compaction job, not from requests.
- **Limits.** 256 KB per push and 1,000 operations per pull keep the worst request small. A device with more pending operations simply makes several pushes.
- **Testing.** The router is tested by calling the handler with a fake request, and the whole server by starting it on a random port in Vitest. No test talks to a database file on disk; each test opens `:memory:`.

## 8. Trust boundaries in the client and the server

The server must not trust what a device pushes, and the device must not trust what the server sends back without checking its shape. Operations arrive as JSON from any device that holds a valid session, so the server validates every field before it stores anything: the kind must be one of the four kinds, the ids must match the id pattern, the text must be a string under the block size limit, and the note must be one the person may edit. An operation that fails validation rejects the whole push with a 400, so a device never ends up with half of a push accepted.

The client applies operations to its local snapshot, and the text of a block is later rendered by the editor as rich text. The renderer already escapes everything it does not recognize as our own markup, and operations do not change that: they carry the same block text that snapshots carry today. What the client adds is a check of each operation's shape before applying it.

```js
const PULL_INTERVAL_MS = 15_000
const idPattern = /^n[0-9a-z]{2,24}$/

class SyncClient {
  after = 0

  constructor(store) {
    this.store = store
  }

  async push() {
    const ops = await this.store.pending()
    if (ops.length === 0) return
    const body = ops.map((op) => JSON.stringify(op)).join('\n')
    const res = await fetch('/sync/push', { method: 'POST', body })
    if (res.ok) await this.store.markSent(ops)
  }

  async pull() {
    const res = await fetch(`/sync/pull?after=${this.after}`)
    if (!res.ok) return
    for (const op of await res.json()) {
      if (!idPattern.test(op.note)) continue // skip bad ops
      await this.store.apply(op)
      this.after = Math.max(this.after, op.seq)
    }
  }
}

const client = new SyncClient(openStore())
setInterval(() => client.push().then(() => client.pull()), PULL_INTERVAL_MS)
```

- The session cookie is `HttpOnly`, `Secure` and `SameSite=Strict`, and the push endpoint also requires a custom request header, so a form on another site cannot push operations on the person's behalf.
- The SSE stream carries only sequence numbers, never note content. Even if a stream were opened by the wrong page, it would reveal only that a note changed.
- The id pattern is the same regular expression on the server and the client, exported from the shared module, so the two checks cannot drift apart.
- The server logs the request id and the number of operations of every push, never their text.

## 9. What happens to attachments

Attachments (images, PDFs and audio recordings) are not part of this change. They are uploaded to their own endpoint, stored by content hash, and referenced from a block by that hash, and an operation that inserts an image block carries the hash, not the file. The only new rule is that the compaction job must not delete an attachment that an operation still refers to, even when the snapshot no longer does, because a device that is behind may still apply that operation.

- An attachment is uploaded before the operation that refers to it is pushed. If the upload fails, the operation stays pending.
- Garbage collection of attachments runs after compaction, and it keeps any hash referenced by a snapshot or by an operation in the last 30 days.
- The size limits of attachments (25 MB per file) do not change.

## 10. Migration order and acceptance criteria

### Phase 1: Shared operation module

- Write the operation types, the ordering function and the rules for applying operations in one module that the server and the client import.
- Test the rules with property tests: for random sequences of operations, applying them in sequence order on two simulated devices must give the same note, whatever order the devices received them in.
- Replace the editor's save with "produce operations and apply them locally", while still uploading snapshots, so the editor change can be shipped and observed on its own.

### Phase 2: Push and pull alongside snapshots

- Add the `oplog` table, the push and pull endpoints, and the sync worker, behind a per-account flag.
- For flagged accounts, push operations and keep uploading snapshots, and compare the note rebuilt from the log with the uploaded snapshot on the server every night.
- Measure upload bytes, request rate, server CPU and memory, and the time from an edit on one device to its appearance on another, against the snapshot model.
- Confirm that a device that stays offline for a week, then edits and reconnects, loses nothing in the comparison.

### Phase 3: The log becomes the source of truth

- Stop uploading snapshots for flagged accounts. The server builds snapshots only by compaction.
- Turn on the optional SSE stream for open notes, and confirm that a lost stream falls back to pulling without missed operations.
- Run compaction on a copy of the production database and check that every compacted note matches the note replayed from its full log.

### Phase 4: All accounts, then removal of the old path

- Enable the flag for all accounts in steps of 5%, 25%, 50% and 100%, with a week between steps and the nightly comparison still running.
- Keep `PUT /notes/:id` working for old clients for 90 days, translating each snapshot into operations on the server.
- Remove the snapshot comparison and the old endpoint once no client has used it for 30 days.
- Keep the existing release process: every change goes through review, CI and a staging deployment before production.

**Acceptance criteria**: (1) no edit lost in the nightly comparison over the whole of phase 2; (2) the median upload per save below 2 KB; (3) the time for an edit to reach another online device below 3 seconds at the 95th percentile; (4) server CPU and storage growth no higher than with snapshots for the same accounts; and (5) every merge rule covered by property tests that run in CI.

## 11. Alternatives and remaining risks

This proposal is not a decision yet. It moves the responsibility for concurrent edits **from an implicit "last save wins" to explicit rules in a small shared module**, and that module, the compaction job and the sync worker are new code that must be written, tested and maintained. The numbers from phase 2 decide whether we go on.

The main open question is **whether block-level operations are fine-grained enough**. If the measurements show that people edit the same block on two devices more often than we expect, or that replacing a block's text on conflict loses work that people care about, we will need character-level operations inside a block, and at that point adopting a CRDT framework for the text of a block (while keeping our own operations for the structure of the note) becomes the better option. The operation format leaves room for that, but the proposal does not include it.

The other risk is operational. SQLite on one server is simple and fast, but it is a single point of failure, and the log makes the database grow faster in the short term, before compaction catches up. The backup and restore procedure must be rehearsed with the log in place.

## 12. Proposed decision

1. **Change the unit of sync from whole-note snapshots to operations on blocks, appended to a log on the server.** Do not adopt a general-purpose CRDT framework in this change.
2. **Let the server assign one sequence number per operation, and have every device apply operations in that order with the rules of one shared TypeScript module.**
3. **Use push and pull over HTTP with newline-delimited JSON, and add an SSE stream that carries only sequence numbers for open notes.** SSE is an optimization, not a requirement, and a device without it must work the same.
4. **Keep the `local`, `shared` and `archived` tiers, the attachment path, and the editor's block model.**
5. **Keep Node.js 22, SQLite in WAL mode, esbuild, Vitest, ESLint and Prettier, and the existing review and release process.**
6. **Prove the change in phases 1 and 2 before the log becomes the source of truth.** Do not treat the example code in this document as tested production code.

---

## References

### Current design (the baseline of this proposal)

- `kelpline-sync-design.md`, revision of 2026-10-28. In particular sections 1, 3.4, 5 to 9, and 12.

### Specifications and primary sources

- [SQLite Write-Ahead Logging](https://www.sqlite.org/wal.html) How WAL mode lets readers continue while a write is committed, and when checkpoints happen.
- [SQLite transactions](https://www.sqlite.org/lang_transaction.html) `BEGIN`, `COMMIT`, and what happens when two connections write.
- [Node.js `node:sqlite`](https://nodejs.org/api/sqlite.html) `DatabaseSync`, prepared statements, and the synchronous API.
- [Node.js HTTP](https://nodejs.org/api/http.html) `createServer`, request streams, and `writeHead`.
- [Indexed Database API](https://www.w3.org/TR/IndexedDB/) Object stores and transactions for the pending queue.
- [WHATWG HTML: The EventSource interface](https://html.spec.whatwg.org/multipage/server-sent-events.html#the-eventsource-interface) Receiving events, reconnection, and credentials.
- [WHATWG HTML: Server-sent events](https://html.spec.whatwg.org/multipage/server-sent-events.html) The event stream format and the `Last-Event-ID` header.
- [WHATWG Fetch](https://fetch.spec.whatwg.org/) Requests from the sync worker and how errors are reported.
- [RFC 6265](https://www.rfc-editor.org/rfc/rfc6265) Cookies, including the `HttpOnly` and `Secure` attributes.
- [SQLite CREATE INDEX](https://www.sqlite.org/lang_createindex.html) The unique index on `(device, clock)` that makes duplicate pushes harmless.
- [TypeScript Handbook](https://www.typescriptlang.org/docs/handbook/intro.html) Union and intersection types used by the operation module.
- [Vitest](https://vitest.dev/guide/) The test runner used for the server and the property tests.
- [JSON Lines](https://jsonlines.org/) The newline-delimited JSON format of pushes and pulls.

**What has been checked** The behavior of SQLite, `node:sqlite`, IndexedDB, EventSource and cookies was checked against the sources above. The operation log of Kelpline Notes, its merge rules, the compaction job, and every number in sections 2 and 10 that is a target rather than a measurement are what this proposal asks to verify, and none of them has been run against production data yet.
