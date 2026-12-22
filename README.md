# Trivia Round

A daily ten-question trivia game. Static front end on GitHub Pages, Postgres and
Google sign-in on Supabase. No build step, no Node, no bundler — the browser
loads the files as written.

## What is in here

```
index.html             Landing page: the date, Play Now, two figures, today's board
play.html              The question screen (daily and free play)
match.html             Twelve rooms, up to 10 players each
categories.html        All categories, and past Q&A per category
archive.html           Past daily rounds, with answers
rankings.html          Today's board and all-time standings
about.html             How scoring, streaks and rooms work
report.html            Report a question
admin.html             Stats, reports, the Contribute queue, question editor, CSV import
404.html

assets/css/theme.css   Colour tokens — dark and light
assets/css/app.css     Components
assets/js/config.js    Your Supabase URL and anon key go here
assets/js/api.js       Supabase client, auth, every RPC wrapper, sample-data fallback
assets/js/ui.js        Shared helpers: account pill, DOM builder, empty states
assets/js/theme.js     Light/dark toggle
assets/js/csv.js       RFC 4180 CSV reader and row validation
assets/js/*.js         One module per page
assets/avatars/*.svg   The 20 characters a player can pick as a picture
assets/sample-questions.csv  Import template

supabase/schema.sql    Tables, row-level security, grading functions
supabase/seed.sql      15 categories, 5 tags, 25 starter questions
supabase/match.sql     Rooms, live scoreboard, server-held clock
supabase/content.sql   Archive, category and ranking reads
supabase/admin.sql     Admin stats, moderation, question import
supabase/country.sql   The country column, and the functions that carry it
supabase/modes.sql     Random and Sprint: endless rounds, the sprint clock, records
supabase/profile.sql   Profile fields, player and site statistics, the four boards
supabase/match-rules.sql  The match clock decides; host picks categories
supabase/room-recycle.sql  A finished room goes back in the pool after 2 minutes
supabase/fix-room-state.sql  room_state() writes a heartbeat, so it cannot be STABLE
supabase/match-private.sql  Room passwords, two players minimum, 10s countdown
supabase/match-reveal.sql  A 5s answer reveal, held-back scores, who got it right
supabase/room-host.sql   The room hands itself on when the host disappears
supabase/contribute.sql   Suggestions from players, and the admin queue
supabase/admin-paging.sql  The question list: pages, category filter, sorting
supabase/admin-categories.sql  Add, rename and remove categories from the panel
supabase/admin-find.sql    The question search also matches an id
supabase/question-updated.sql  questions.updated_at, and an Edited column
supabase/match-history.sql  Who placed where in a finished match; 20x10 defaults
supabase/profile-modes.sql  Per-mode profile stats, and matches won
supabase/leak-review.sql   Questions the leak audit flags that are fine as they are
supabase/guest-daily.sql  The daily round without an account
supabase/sprint-race.sql  Fixes the sprint's last-second "could not fetch" error
supabase/match-order.sql  Who answered first, and what the question was worth
supabase/challenge.sql    Challenge mode: the same questions, played separately
supabase/challenge-stats.sql  Challenge in the profile, and player stats for admins
supabase/daily-no-reuse.sql  A question is in the daily round at most once, ever
supabase/fix-fractions.sql  One-off: undoes a spreadsheet's date conversion
supabase/fix-true-false.sql  One-off: TRUE/FALSE in capitals back to Yes/No
supabase/fix-answer-leaks-*.sql  One-off: 504 questions that named their answer
supabase/revoke-internals.sql  Closes the internal functions to clients
supabase/cron.sql      Scheduled jobs (pg_cron)
supabase/push.sql      Push subscriptions, and who gets today's reminder

install.html           How to add the site to a phone's home screen
manifest.webmanifest   What makes the site installable: name, icons, standalone
sw.js                  Service worker: shows notifications, opens the tapped page
assets/js/push.js      Registers sw.js, the nav bell and its notification switch
.github/workflows/daily-reminder.yml  Sends the reminder at 08:00 Manila

data/                  Question-bank CSVs
docs/question-bank-brief.md  The spec those CSVs are written to

tools/build_pages.py       Generates the indexable pages and sitemap.xml
tools/import_questions.py  Loads a question CSV into Supabase
tools/run_sql.py           Runs the SQL files against Supabase
tools/send_push.py         Sends the daily reminder (run by GitHub Actions)
tools/vapid_keys.py        Makes the key pair that signs push notifications
tools/serve.py             The local dev server, with caching off
tools/version_assets.py    Stamps one cache-busting version on every page
```

Run the SQL files in this order: `schema.sql`, `seed.sql`, `match.sql`,
`content.sql`, `admin.sql`, `country.sql`, `modes.sql`, `daily-no-reuse.sql`,
`profile.sql`, `match-rules.sql`, `room-recycle.sql`, `fix-room-state.sql`,
`match-private.sql`, `match-reveal.sql`, `room-host.sql`, `contribute.sql`, `admin-paging.sql`,
`admin-categories.sql`, `admin-find.sql`, `question-updated.sql`,
`match-history.sql`, `profile-modes.sql`, `leak-review.sql`,
`guest-daily.sql`, `sprint-race.sql`, `match-order.sql`, `challenge.sql`,
`challenge-stats.sql`, `push.sql`, `revoke-internals.sql`,
`cron.sql`. Each leans on the ones before it, so the
order matters, and `revoke-internals.sql` must come after anything that
creates or replaces a function.

`fix-fractions.sql` and `fix-true-false.sql` are not in that list. They
repair rows that were already imported and do nothing on a fresh database,
where the corrected CSV is loaded instead. What damaged them was opening a
question CSV in a spreadsheet and saving it: `5/6` is read as 5 June and
written back as `05-Jun`, so a maths question offered four dates as its
answers, and `True` is read as a boolean and written back as `TRUE`. Open
these files with Data → From Text/CSV and set every column to Text, or edit
them somewhere that does not guess. `import_questions.py` warns about both.

A two-option question is answered **Yes / No**, not True / False — the bank
is all one way now, and the importer says so when a file is not.

**Why that last one exists.** A new function here is granted to clients twice
over, by two different mechanisms, and shutting only one of them leaves the
function open.

1. Postgres grants EXECUTE on a new function to PUBLIC, and every role
   inherits PUBLIC. So `revoke all on function f() from anon, authenticated`
   revokes a grant those roles never had: it reads like a lock and is a no-op.
2. This project also carries Supabase's default privileges, which grant
   EXECUTE on new functions in `public` to `anon`, `authenticated` and
   `service_role` **by name**. A named grant is not a PUBLIC grant, so
   revoking from `public` does not touch it either.

Revoke from `public` *and* from the roles you mean to exclude.
`create or replace` re-grants both ways every time, so rerun
`revoke-internals.sql` after touching those functions. Never read the source
to decide whether a function is locked — ask the database:

```sql
select p.proname, p.proacl::text,
       has_function_privilege('authenticated', p.oid, 'execute')
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'the_function';
```

## The theme

Light by default, with a real dark counterpart. The toggle writes `data-theme`
on `<html>` and remembers the choice; with no choice saved it follows the
operating system.

There is **no single accent colour**. `theme.css` defines a hue set,
`--h1`..`--h10`, each paired with a `--h*-soft` tint. Every hue is dark enough
in light mode, and light enough in dark mode, to carry `--on-hue` text at
4.5:1, so any hue is safe as a fill. Categories, chips and tiles take a hue by
index: add `.hue-3` to a container and its `.chip__dot` or `.mode__icon`
follows automatically, or use `hueClass(i)` from `ui.js`.

The `--accent-*`, `--ochre` and `--card-shadow` names at the bottom of
`theme.css` are aliases kept so older markup keeps working. Prefer the new
names in anything you write.

The page is built up in layers: a saturated colour field on `<html>`, and
translucent surfaces — the nav pill, sheets, cards, answer rows — that let it
through. `--glass-bg` and `--glass-blur` are the only two knobs any surface
reads, so the fallbacks at the foot of `theme.css` reroute the whole page at
once: phones keep the translucency but drop the blur, a browser without
`backdrop-filter` goes nearly solid, and `prefers-reduced-transparency` goes
fully solid.

**Icons are line glyphs in `--icon` at 22–24px with nothing behind them.** They
were saturated squircle tiles; a screen full of them reads as clutter, and the
colour belongs in the field. Keep new icons flat, single-weight and quiet.

Two screens set the pattern for everything else, both drawn from
`design/ios-kit.html` (direction C):

- **The landing page** is a date pill, the title, one line of meta, Play Now,
  and three glass sheets. Nothing else. Modes, the category grid, the score
  chart and the round strip were removed from it deliberately — Categories,
  Rankings and Match live in the nav, Archive in the footer.
- **The question screen** has no nav at all: a Leave pill, a row of progress
  dots, a clock pill, one sheet holding the tags and the question, four answer
  rows, and one dark button.

Two things that look like style but are load-bearing:

- The backdrop lives on `<html>` as ordinary layered backgrounds. It was
  fixed-position pseudo-elements with negative z-index, which got composited
  *over* the animated cards and washed the whole page out.
- The staggered entrance is gated on a `.tr-animate` class that `theme.js`
  adds only once the page is visible. It starts at opacity 0, so without that
  gate a throttled background tab or a JS failure leaves the page blank.

## Releasing a change to assets

**After changing anything under `assets/`, run this and commit the result:**

```powershell
python tools/version_assets.py --bump
```

It stamps one version number on every page — the CSS links, the `<script
src>` entries, and an import map that rewrites every module URL. Currently
`v=13`.

The import map is the part that matters. ES modules import each other by
relative path, so `?v=` on the `<script src>` alone would bust `play.js` and
leave it pulling a cached `api.js`. A half-updated graph fails in stranger
ways than a wholly stale one — and that is not hypothetical: removing the
question timer deleted the `#clock` element, a browser holding the previous
`play.js` ran `$('clock').textContent` against the new markup, and the page
rendered nothing at all, with no error card, because the code that draws
error cards had not run either.

The map keys are relative, so the same markup works at `/` locally and at
`/TriviaRound/` on Pages. Don't hand-edit the generated block.

Locally, `tools/serve.py` sends `no-store` and ignores conditional requests,
so the dev server never serves a stale file regardless.

## Artwork

All of it is drawn in this repo. Nothing is downloaded, nothing is licensed,
and nothing leaves the site at runtime.

- `assets/js/icons.js` — the line icon set. 24px box, stroke only, 1.8 weight,
  round caps, `currentColor`. `categoryIcon(slug)` gives a category its icon;
  `iconMarkup(name)` gives any of the interface ones.
- `assets/js/art.js` — the mascot and the spot illustrations. `mascot(mood)`
  takes `idle`, `happy`, `think`, `sad` or `cheer`. `scene(name)` takes
  `empty-board`, `empty-archive`, `round-complete` or `no-questions`. Both
  paint from theme variables, so one drawing serves light and dark and takes
  the hue of whatever `.hue-N` container it sits in.
- `assets/js/avatar.js` — avatars generated from the username with a small
  hash, so the same person always gets the same character with nothing stored
  and no third-party request. The characters are abstract shapes rather than
  faces with skin tones, deliberately.

To give a new empty state artwork, pass a scene name as the fifth argument to
`showState()`.

## Run it locally

The pages use ES modules, which browsers refuse to load over `file://`. Serve
the folder instead — Python 3.11 is already on this machine:

```powershell
python -m http.server 8000
```

Then open <http://localhost:8000>. Until you add Supabase keys it runs on sample
data, so you can click through the theme toggle and the question flow right away.

## Supabase setup

**1. Create the project.** <https://supabase.com> → New project. Pick the
Singapore region — it is the closest to Manila. Save the database password.

**2. Create the tables.** SQL Editor → New query → paste each file and run it,
in this order: `schema.sql`, `seed.sql`, `match.sql`, `content.sql`,
`admin.sql`, `country.sql`.

**3. Turn on Google sign-in.** This is two sides.

In Google Cloud Console (<https://console.cloud.google.com>):
- APIs & Services → OAuth consent screen → External → fill in the app name and
  your email.
- APIs & Services → Credentials → Create credentials → OAuth client ID → Web
  application.
- Under **Authorised redirect URIs** add exactly this, with your own project ref:
  `https://<project-ref>.supabase.co/auth/v1/callback`
- Copy the Client ID and Client Secret.

In Supabase:
- Authentication → Providers → Google → enable, paste the Client ID and Secret.
- Authentication → URL Configuration:
  - **Site URL**: `https://jrobles-27.github.io/TriviaRound/`
  - **Redirect URLs**: add both
    `http://localhost:8000/**`
    `https://jrobles-27.github.io/TriviaRound/**`

**4. Wire up the keys.** Supabase → Settings → Data API for the URL, Settings →
API Keys for the anon (publishable) key. Put them in `assets/js/config.js`:

```js
export const SUPABASE_URL = 'https://abcdefgh.supabase.co';
export const SUPABASE_ANON_KEY = 'eyJhbGci...';
```

The anon key belongs in public source. It identifies the project; it grants
nothing, because every table is behind row-level security. **Never put the
`service_role` key in this repo** — it bypasses all of it.

**5. Make yourself an admin.** Sign in once on the site so your profile row is
created, then in the SQL editor:

```sql
update public.profiles set role = 'admin' where username = 'your-handle';
```

**6. Keep the daily round topped up.** `build_daily_set()` creates a day's
questions on first request, so nothing breaks without this. To build them ahead
of time, add a scheduled job: Supabase → Integrations → Cron → new job, every
day at 15:50 UTC (23:50 Manila), running `select public.build_daily_set((now() at time zone 'Asia/Manila')::date + 1);`

## GitHub setup

The repository is already set up: branch `main`, remote
`https://github.com/jrobles-27/TriviaRound.git`. Commit and push from GitHub
Desktop, or from a terminal.

**`git` is not on PATH on this machine.** GitHub Desktop bundles its own copy
and keeps it to itself, so a bare `git` command reports "not recognised". Use
the full path:

```powershell
& "$env:LOCALAPPDATA\GitHubDesktop\app-3.7.1\resources\app\git\cmd\git.exe" status
```

That path contains the GitHub Desktop version and changes when it updates. For
a `git` that keeps working, either install
[Git for Windows](https://git-scm.com/download/win) alongside it, or add the
folder to PATH once:

```powershell
[Environment]::SetEnvironmentVariable('Path', $env:Path + ';' + "$env:LOCALAPPDATA\GitHubDesktop\app-3.7.1\resources\app\git\cmd", 'User')
```

Then the usual:

```powershell
git add -A
```

```powershell
git commit -m "Site, schema, tooling, question bank"
```

```powershell
git push -u origin main
```

**Turn on Pages**: repository → Settings → Pages → Source: *Deploy from a
branch* → Branch `main`, folder `/ (root)` → Save. The site appears at
`https://jrobles-27.github.io/TriviaRound/` within a minute or two.

The `.nojekyll` file in the root is deliberate: without it GitHub Pages runs
Jekyll, which ignores folders beginning with an underscore and can drop files.

### When you buy a domain later

Add a `CNAME` file containing the bare domain, point the DNS at GitHub, then
update the Supabase **Site URL** and **Redirect URLs** to match. The Google
Cloud redirect URI does not change — it points at Supabase, not at your site.

## Playing without an account

The daily round is open to anyone. A Google sign-in before the first question
is the most expensive thing on the site — it is a decision, and it comes
before the visitor has any reason to make one — so the round does not ask, and
the invitation goes on the results screen instead, where there is something to
point at.

Two functions in `guest-daily.sql`, both small:

- `guest_daily()` returns today's ten questions. No attempt row, no answers,
  no streak, no place on any board. Nothing about a guest round is written
  down, which is both the point and the reason to sign in afterwards.
- `grade_daily_question()` grades one answer. It refuses any question that is
  not in today's daily set, so it cannot be used to walk the bank. It is
  granted to `anon` and revoked from `authenticated`, so a member's own round
  still goes through `submit_answer()`, which records it and allows one answer
  per question.

Random and Sprint stay signed-in only: they count towards a record, so they
need somebody to count for. `play.html` says so on the mode chooser rather
than letting someone pick a mode and meet a wall on the other side of the tap.

**The trade-off, stated plainly.** Any endpoint that grades an answer for a
caller with no identity can be asked the same question four times. Someone
can open a private window, learn today's ten answers, and then sign in and
score ten out of ten. That was always possible in principle — a member could
read the answers by playing — but it is now cheap, and the daily board rests
on people not wanting to. If that stops being true the fix is to serve guests
a separate ten rather than today's ten.

## How cheating is prevented

`questions` has no SELECT policy, so no client can read `correct_index`, even
with the anon key and a hand-written query. Rounds are served by
`start_daily()` and `start_free_play()`, which return prompts and options only.
`submit_answer()` is the single place the comparison happens; it checks that the
attempt belongs to you, that the question is part of that round, and that you
have not already answered it, then writes the score itself. The browser is never
trusted with a score.

The one deliberate hole is the guest daily round, described above.

## Match rooms

Twelve rooms exist permanently and are reset rather than created. The first
player into an empty room becomes host and picks the length (5–20 questions)
and the clock (5–30 seconds). Up to ten players.

There is no background worker. `advance_room()` is idempotent and takes the
index it expects to move on from, so every client can safely call it on a
timer. It is the clock that ends a question, never everyone having answered —
the people who answered first are still reading, and the reveal has to land on
all of them at once.

**A question has three moments**, all of them server timestamps:

| | | |
|---|---|---|
| `deadline` | `round_started_at + seconds_per_question` | the clock runs out |
| `reveal_at` | `deadline + 1s` | the answer opens |
| `next_at` | `reveal_at + 5s` | the next question |

The second is the one to be careful with. `reveal_at` is deliberately the same
instant as the late-answer cut-off in `submit_room_answer()`: before, an answer
arriving in the second after the deadline still scored while `room_reveal()`
had already opened, so a crafted client could read the answer and then send it.
One instant, both rules — a question is either answerable or knowable, never
both. Move one and you must move the other.

**Scores are held back to the reveal.** `submit_room_answer()` adds points to
`room_players.score` as they are earned, but `room_state()` does not hand that
column out: it sums `room_answers` over the questions whose reveal has already
opened. Otherwise the scoreboard jumped the moment somebody answered, which
told the whole room who was right while the question was still live. Each
player also carries `last_correct` — true, false, or null for no answer —
and it is null for everyone until the reveal opens.

`room_state()` also returns `server_now`, and `match.js` compares every
deadline against that rather than against `Date.now()`. A browser a few
seconds fast saw each new question as already expired and asked to advance
immediately, which is one half of "it just skipped to the next one"; the other
half was the client only ever asking for the reveal while the clock still had
time left, which is exactly when `room_reveal()` returns null.

**The host is whoever has been there longest and is still reporting in.** If
they go, the room goes to the next one who arrived, then the next, and the
last one out closes it. `leave_room()` does that instantly for somebody who
presses Leave Room — but almost nobody does. They close the tab, the laptop
sleeps, the train goes into a tunnel, and none of that calls anything.

So leaving is a question the database answers for itself. Every player in a
room calls `room_state()` every 2.5 seconds, which stamps
`room_players.last_seen`, and `reap_room()` reads it: drop whoever has gone
quiet, hand the room to the longest-serving player left, reset it when there
is nobody. `room_state()` calls it, so the handover happens for the people
watching rather than waiting on the cron job.

Three things about `reap_room()` that are load-bearing:

- **Ninety seconds, and not less.** A background tab has its timers throttled
  to about one a minute, so somebody who switches away while waiting for
  friends is still reporting in, just slowly. A 30-second window would throw
  them out of the room for looking at something else.
- **A waiting room drops stale players; a running one does not.** Mid-match
  that row carries the score, and a reload must not cost anyone their points.
  A running room with nobody left in it is reset whole instead.
- **It takes no lock unless it has something to do.** `FOR UPDATE` on the
  room row is held to the end of the transaction, so taking it on every poll
  would put each player's `room_state()` behind every other player's. The
  fast path at the top checks the host and the stale count without locking.

Everything locks `rooms` before `room_players`, in that order. `leave_room()`
did the opposite, which is a deadlock waiting for two people to leave at once.

`sweep_rooms()` runs `reap_room()` over all twelve and resets any room that
finished more than two minutes ago. **Nothing calls a function on its own**,
which is how this was broken for a while: the function existed and no caller
did, so an abandoned room held its slot forever. Three things call it now —
`room_state()` on every poll, the `sweep-dead-rooms` cron job every minute in
`supabase/cron.sql`, and `match.js` whenever the lobby loads.

When a room does let go of someone, `room_state()` returns `in_room: false`
and the page slips back in if the room is still open — reusing the password
it joined with — or says so and offers the lobby if it is not.

## Admin panel

`admin.html`, gated on `profiles.role = 'admin'`. Every admin function
re-checks `is_admin()` inside Postgres, so hiding the page is cosmetic and the
real barrier is in the database.

It has seven tabs: site stats with a 14-day chart and the hardest questions,
the report queue, the suggestion queue from the Contribute page, a question
browser with paging, a category filter and sorting, a single-question editor,
CSV bulk import, and categories.

### Questions that give their own answer away

`tools/answer_leaks.sql` finds them:

```powershell
python tools/run_sql.py tools/answer_leaks.sql --csv audit/answer-leaks.csv
```

No rows means nothing is leaking. There is no `audit/answer-leaks.csv` in the
repository for that reason — the export is only written when there is
something to export.

A question leaks when a distinctive word is in the prompt **and** in the
correct option **and** in none of the wrong ones. That last condition carries
the whole idea: "Which Studio Ghibli film has the character Totoro?" answered
by *My Neighbour Totoro* is free marks, but it would be a fair question if
every option carried Totoro, because then the word picks nothing out.

What counts as distinctive is decided by the bank rather than by a stopword
list somebody has to keep up to date. Each word is scored by how many prompts
it appears in: "totoro" and "coriander" are in one each, while "which", "film"
and "state" are in hundreds and fall out on their own. The `rarest` column is
that count for the most distinctive leaking word, so it doubles as a
confidence ranking: 1 to 3 is nearly always a proper noun and nearly always a
real giveaway, while 4 and up is a coin toss needing a human.

**The audit now comes back empty.** All 529 questions it flagged have been
read; 504 were rewritten, in `supabase/fix-answer-leaks-*.sql`. The prompt was
rewritten rather than the options every time: the options were already good
distractors, and a prompt forbidden from naming its answer is usually the
better question — "Which city has the Sydney Opera House?" becomes one you can
get wrong. Thirteen were factually wrong too and are corrected; the file
comments say which and how.

Running the audit again is how you check new questions, not how you re-check
these. Two things keep it from handing back what has already been dealt with:

- **True/false questions are excluded.** The format puts both words in the
  prompt and one of them is always the answer, so all 17 of them tripped the
  rule while giving nothing away. A detector that cries wolf on a whole
  question type is worse than no detector.
- **`question_leak_ok` records the ones read and passed.** Fifteen questions
  cannot avoid naming their answer and are still worth asking: a capital named
  after its country, a currency named after its territory, the Berlin Wall.
  They are listed with reasons in `audit/leak-review-accepted.csv`, and
  `supabase/leak-review.sql` sets up the table. A trigger deletes a question's
  row when its prompt, options or answer change, so a pass never outlives the
  wording it was given for.

The audit also turned up something it was not looking for: **the bank repeats
its famous questions.** My Neighbour Totoro had four copies, the WHO four, the
Statue of Liberty and the Local Government Code three each. They only became
visible because rewriting a leak means reading the question properly. Each
copy was pointed at something its twins do not ask — 4576 at the Catbus, 8197
at the stones on the grave in Jerusalem — rather than left asking the same
thing twice. There are certainly more duplicates that never leaked, and
nothing here finds those.

**The search box takes an id as well as text.** This matters because of what
an edit does: correcting a question's wording takes it out of the search that
found it, and changing its status takes it out of the status filter, so after
a save the text you searched for is the one thing that no longer leads back to
the row. The id is the only handle an edit cannot change. Saving also leaves a
**Show it in the list** button next to "Saved as question 6102" — it puts that
id in the search box, opens both filters to everything and switches to the
Questions tab, so the row you just saved is the only one on screen.

**The Edited column** sorts by `questions.updated_at`, which a trigger sets on
every write — four paths reach the table (the editor, the status dropdown, a
one-off script, an admin writing through the REST API) and the table should not
depend on all four remembering. Sorting by it puts the questions you last
corrected at the top, which is the other way back to one.

Before that column existed, the only trace an edit left was the row's physical
position: a bulk-imported table sits in the heap in id order, an `UPDATE`
rewrites the row at the end, so an edited row ends up out of line with its id.
That is how questions 3024 and 5186 were identified as the two edited by hand.
It is a trick and not an answer — it cannot survive a `VACUUM FULL`, and it
cannot tell a panel edit from a `fix-*.sql` run.

Existing rows were backfilled from `created_at`, not from the time the column
was added: the table cannot say when something was edited before it recorded
it, and marking all 6,543 questions as edited that day would have been worse
than admitting the gap. So **"edited" means "created, or edited since 12
December 2026"**, and the two questions corrected before then read as
untouched until the next time they are saved.

Editing fills the whole form, the source URL and tags included. It has to:
`admin_save_question` is given the entire question and writes every column, so
a field the form leaves blank is a field the save clears. For the same reason
the status select carries *retired* — a select handed a value it has no option
for goes blank, and a blank status saves as `draft`, which would quietly
unpublish the question being corrected.

**Categories** are rows in a table, and everything that lists them reads that
table — the Random picker, a match host's subjects, both admin dropdowns, the
generated category pages — so adding one is all it takes. The panel fills the
address in from the name (`Space & Astronomy` → `space-astronomy`) and both
admin dropdowns are repopulated on save, so a new category can be used in Add
and Import immediately, without a reload.

**It appears for players once it holds a live question.** An empty category in
the Random picker or a host's subject list is a dead end — `start_random()`
and `start_room()` would find nothing and raise — so `play.js` and `match.js`
offer only categories with a live count above zero. The admin panel lists
every category whatever its count, because that is where an empty one gets
filled. Its generated page appears on the next `build_pages.py` run.

Renaming is allowed, including the address, because a typo in a category
created a minute ago should be fixable. Changing the address changes where
that category's page lives and breaks any saved link, and the panel says so
before it happens. Deleting is offered only for a category with nothing filed
under it at all, drafts included; `questions.category_id` is `not null` with
no cascade, so the alternative is a foreign key error nobody can read.

**CSV import** accepts two header styles. The question-bank format:

```
question, option_a, option_b, option_c, option_d, answer,
explanation, category, country, difficulty
```

where `answer` is the correct option's own text, copied exactly. And the older
one, still supported:

```
category, difficulty, prompt, option_a, option_b, option_c, option_d,
correct, explanation, tags, source_url, status
```

where `correct` is A/B/C/D or 0–3. You can mix: any file with `prompt` or
`question`, two to four options, and either `answer` or `correct` will load.
Leave `option_c` and `option_d` blank for true/false. `tags` is semicolon
separated. Any other column — `verified`, say — is read and ignored.

A CSV row with no `status` column is imported as **live**, not draft, because
a bank is loaded to be played. The Import tab has a selector to override that
for the whole file.

Check File validates every row in the browser first and shows exactly what is
wrong where. Import then sends the good rows in batches, each row in its own
transaction, so one bad row never loses the rest of the file and a large file
never arrives as one enormous request.

### Loading a few thousand at once

The Import tab is fine for a few hundred rows. Past that, use the command
line, which talks to PostgREST directly instead of holding a browser tab open:

```powershell
$env:SUPABASE_URL = "https://abcdefgh.supabase.co"
```

```powershell
$env:SUPABASE_SERVICE_KEY = "<service_role key>"
```

```powershell
python tools/import_questions.py data/data-bank-set1.csv --dry-run
```

```powershell
python tools/import_questions.py data/data-bank-set1.csv
```

It validates every row the same way the browser does, skips questions that ask
the same thing with the same answer as an earlier row (`--keep-duplicates`
turns that off), and skips prompts already in the table, so running it twice
is harmless. `--status draft` holds the whole file back.

This and `build_pages.py` are the only two things that use the `service_role`
key. It is read from the environment and never written to disk.

## SEO: generating the indexable pages

The app is client-rendered, which gives crawlers nothing. `tools/build_pages.py`
writes real HTML — questions and answers already in the markup, plus FAQPage
structured data — for every category and every past daily round, and rebuilds
`sitemap.xml`.

```powershell
$env:SUPABASE_URL = "https://abcdefgh.supabase.co"
```

```powershell
$env:SUPABASE_SERVICE_KEY = "<service_role key>"
```

```powershell
python tools/build_pages.py --site-url https://jrobles-27.github.io/TriviaRound
```

Then commit the generated `c/`, `r/` and `sitemap.xml`. Use `--dry-run` first if
you want to see what it would write.

This is the one place the `service_role` key is used. It is read from the
environment and never written to disk — do not paste it into any file in this
repository.

**A question is published only after it has appeared in a daily round on an
earlier date.** That rule lives in `published_question_ids()` in the database,
not in the script, so the generator cannot leak today's answers even by mistake.
Which is the whole point: the archive gives Google several hundred pages of
genuine Q&A while the live game stays unspoiled.

## Home screen app and notifications

It is not an app-store app. `manifest.webmanifest` and `sw.js` make the site
installable, so a phone can add it to the home screen, where it opens full
screen with no browser bar. `install.html` (footer: Get the App) walks people
through it.

Notifications are the reason to do that. On iPhone and iPad, web push only
exists for a site opened from the home screen (iOS 16.4+); in a Safari tab
there is no push at all, and the bell says so instead of offering a switch
that cannot work. Android Chrome can do it from a tab too.

**How it fits together.**

- `push.js` adds a bell to the nav. Its switch asks permission, subscribes
  with the public VAPID key from `config.js`, and saves the subscription
  through `save_push_subscription()`.
- `push_subscriptions` has no policies; only the two player functions and
  the two sender functions touch it.
- `.github/workflows/daily-reminder.yml` runs `tools/send_push.py` at 08:00
  Manila. `push_targets()` picks who is subscribed, not reminded today, and has
  not started today's daily round. Subscriptions the push service reports as
  gone (404/410) are deleted.
- `sw.js` shows the notification and opens the daily round when it is tapped.
  It caches nothing, deliberately: `version_assets.py` already handles
  caching, and a second copy of the site in a service worker cache is exactly
  the stale-half-of-the-graph failure that script exists to prevent.

**Setup, once.**

1. Keys: `python tools/vapid_keys.py` writes `~/.triviaround/vapid.json`
   (outside the repo) and prints the public key, which goes in `config.js` as
   `VAPID_PUBLIC_KEY`. Already done; do not regenerate, as new keys orphan
   every existing subscription.
2. Database: run `supabase/push.sql`.
3. GitHub: repository → Settings → Secrets and variables → Actions → add
   `SUPABASE_URL`, `SUPABASE_SERVICE_KEY` and `VAPID_PRIVATE_KEY` (the
   `private_key` value from `vapid.json`).
4. Test: Actions → Daily reminder → Run workflow, tick "send to every
   subscriber".

GitHub turns scheduled workflows off in a public repository after 60 days
without a commit. Running it by hand switches it back on.

## Scoring

A correct answer is worth 60 points flat plus up to 40 for speed, measured
against a 30-second question. A wrong or timed-out answer is worth nothing.
Accuracy therefore matters more than reflexes, which is the intended balance for
a knowledge game.
