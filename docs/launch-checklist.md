# Trivia Round — launch checklist

Do these in order. Steps 1–9 get the game running on your machine with the
real question bank behind it; 10–15 put it on the internet. Nothing after
step 1 is hard to undo.

**Where things stand, 1 December.** Steps 1–13 are done. The site is live at
<https://jrobles-27.github.io/TriviaRound/>, reading 4,850 questions from
Supabase, with the leaderboard working and tomorrow's round already built.
What is left: **sign in once on the live site**, and the **SEO pages**
(14–15), which cannot produce anything until the game has run a few days.

One known gap, not a step: **`sweep_rooms()` is never called.** No client
calls it and no job runs it, so an abandoned match room is never reset and
stays occupied. It needs either a cron entry or a call from `match.js`.

---

## 1. Commit the project

Already in place: GitHub Desktop 3.7.1, the repository on `main` with one
`Initial commit` holding only `.gitattributes`, and the remote
`https://github.com/jrobles-27/TriviaRound.git`. Identity is set to Jeffrey
Robles. Everything else in the folder is untracked, so the work itself is not
committed yet.

The simplest path is GitHub Desktop: open it, pick this repository, write a
summary like `Site, schema, tooling, question bank`, **Commit to main**, then
**Push origin**.

From a terminal it needs the full path, because GitHub Desktop's git is not on
PATH — which is why `git` on its own reports "not recognised":

```powershell
& "$env:LOCALAPPDATA\GitHubDesktop\app-3.7.1\resources\app\git\cmd\git.exe" add -A
```

```powershell
& "$env:LOCALAPPDATA\GitHubDesktop\app-3.7.1\resources\app\git\cmd\git.exe" commit -m "Site, schema, tooling, question bank"
```

That path carries the version number and will break on the next GitHub Desktop
update. To get a plain `git` command that keeps working, either install
[Git for Windows](https://git-scm.com/download/win) — it is the same program
and the two coexist fine — or add the folder to PATH:

```powershell
[Environment]::SetEnvironmentVariable('Path', $env:Path + ';' + "$env:LOCALAPPDATA\GitHubDesktop\app-3.7.1\resources\app\git\cmd", 'User')
```

---

## 2. Create the Supabase project

<https://supabase.com> → New project.

- **Region: Singapore.** It is the closest to Manila, and this is the one
  setting you cannot change later without rebuilding the project.
- Save the database password somewhere safe.

---

## 3. Run the SQL — done

All six ran against the project; `safe_questions` had a real bug on first
execution, which is fixed in `schema.sql` and `country.sql`. For the record,
the order was:

SQL Editor → New query → paste one file, Run, then the next. Order matters;
later files redefine functions the earlier ones create.

1. `supabase/schema.sql`
2. `supabase/seed.sql`
3. `supabase/match.sql`
4. `supabase/content.sql`
5. `supabase/admin.sql`
6. `supabase/country.sql`

Each should finish with "Success. No rows returned". If one errors, stop and
fix it before the next — they build on each other.

---

## 4. Turn on Google sign-in — done

Confirmed on the project: the Google provider is enabled, client ID and
secret are set, and the redirect allow list holds `http://localhost:8000/**`.

One thing is still at its default and will matter at step 12: **Site URL is
`http://localhost:3000`**, which is neither your local port nor the live site.
It is harmless for now, because the app passes its own redirect and that is
allow-listed, but it wants to become the Pages URL before launch.

What was involved, for the record:

**In Google Cloud Console** (<https://console.cloud.google.com>):

- APIs & Services → OAuth consent screen → External → app name and your email.
- APIs & Services → Credentials → Create credentials → OAuth client ID → Web
  application.
- Authorised redirect URIs — add exactly this, with your own project ref:
  `https://<project-ref>.supabase.co/auth/v1/callback`
- Copy the Client ID and Client Secret.

**In Supabase:**

- Authentication → Providers → Google → enable, paste both values.
- Authentication → URL Configuration → Redirect URLs → add
  `http://localhost:8000/**` for now. The live URL comes in step 12.

---

## 5. Put the keys in the site — done

Nothing to do. `assets/js/config.js` already holds the project URL and the
publishable key; I read them from the Management API and filled them in while
connecting the database, and it is committed.

For reference, had you done it by hand: Supabase → Settings → **Data API** for
the URL, Settings → **API Keys** for the publishable key, into

```js
export const SUPABASE_URL = 'https://xlgzvsjubvktwzqyxjpx.supabase.co';
export const SUPABASE_ANON_KEY = 'sb_publishable_...';
```

That key belongs in public source. It names the project and grants nothing on
its own, because every table is behind row-level security. Supabase issued the
newer `sb_publishable_` format rather than a legacy JWT; it works with the
pinned supabase-js, which I checked rather than assumed. **The secret /
`service_role` key never goes in a file.**

---

## 6. Run the site locally and sign in — your turn

```powershell
python tools/serve.py
```

(Not `python -m http.server`. That one sends no cache headers, so the browser
can hold an old copy of a JS file for hours and your edits appear to do
nothing. `tools/serve.py` serves the same folder with caching off.)

Open <http://localhost:8000>. The "Sample data" banner should be gone and the
account pill should read **Sign In**.

**Sign in with Google.** This is the first thing that has not been done for
you, and it is the gate on everything below — it creates your profile row,
which step 7 needs, and no round can start without an account, because
`start_daily()` is granted to signed-in users only.

If the popup fails, the likely cause is a redirect URL mismatch. The allow
list currently holds `http://localhost:8000/**`, which is right for local
work.

---

## 7. Make yourself an admin — done

Signing in created the profile `jrob` / JRob, and it is now `role = 'admin'`.
`admin.html` should open for you. Every admin function re-checks `is_admin()`
inside Postgres, so hiding the page was only ever cosmetic; the real barrier
is that row.

One consequence worth knowing: as an admin you **can** read the `questions`
table, answers included, because the policy on it is `is_admin()`. That is
deliberate — the admin panel needs it — but it means your account is not a
fair test of whether answers leak. Checked separately with an ordinary
player's identity:

| | ordinary player | signed-out visitor |
| --- | --- | --- |
| questions | 0 | 0 |
| answers | 0 | — |
| attempts | 0 | — |
| categories | 15 | 15 |
| rooms | 12 | — |

Zero questions readable, which is the whole basis of the anti-cheat design.

---

## 8. Load the question bank — done

**4,850 live questions are in the database.** 4,825 came from
`data/data-bank-set1.csv`, on top of the 25 from `seed.sql`; 179 rows were
skipped as near-identical to an earlier question, and 3 already existed. The
pairs that were skipped are listed in `data/near-duplicates-set1.csv`.

```
total 4,850 · Philippines 1,004 · 103 countries · 3,302 with a country
easy 1,607 · medium 2,283 · hard 960
```

To load another set later:

```powershell
python tools/import_questions.py data/your-file.csv --dry-run
```

```powershell
python tools/import_questions.py data/your-file.csv
```

It picks up the credentials from the environment, skips prompts already in the
table, and writes a duplicate report with `--dupes-out`.

---

## 9. Check it worked — done

Two rounds played on 1 December, and the whole path holds up:

| | mode | score | correct | answers written | time |
| --- | --- | --- | --- | --- | --- |
| 1 | free | 720 | 8/10 | 10 | 109s |
| 2 | daily | 667 | 7/10 | 10 | 69s |

Both finished cleanly, ten answer rows each, scores written server-side.
`my_stats()` returns streak 1, accuracy 75%, 20 answered, best rank 1; the
daily board shows jrob on 667 with the Google avatar; `category_counts()`
reports all 15.

Two things that came out of it:

- **Accuracy counts free play.** 15 correct out of 20 across both rounds, so
  75%. That is one of the open decisions below, now with a real number
  against it.
- **Today's round is spent.** It was built from the 25 seed questions before
  the import and has now been played, so it is no longer worth rebuilding —
  that would shuffle the board under an attempt that already exists.
  Tomorrow's draws from all 4,850.

The original instructions, for a future check:

Already confirmed: 12 tables with row-level security, 39 functions, the counts
above, and `safe_questions` returning a correctly shaped round with no
`correct_index` in the payload. The Categories page shows the real totals.

**Left to check, and it needs step 6 first:** play a round at
<http://localhost:8000/play.html?mode=daily>. You should see a category chip,
a country chip where the question has one, a real explanation after locking
in, and a score. Then open `admin.html` and confirm the stats load.

One thing to know: today's round was built by `seed.sql` before the import, so
its ten questions all come from the original 25. Nobody has played it. It can
be rebuilt from the full bank on request; tomorrow's will use everything
regardless.

---

## 10. Push, and turn on Pages — done

**<https://jrobles-27.github.io/TriviaRound/> is live**, served by GitHub with
a ten-minute cache. Checked on 1 December:

- Categories shows the real totals from the database — History 446, Science
  445, and the rest — so the published site is talking to Supabase, not
  falling back to sample data.
- Rankings shows `jrob` at 7/10 for 667, meaning `daily_leaderboard()` works
  from the live origin.
- No console errors on either page.

---

## 11. Placeholder URLs — done

The canonical tags in `index.html`, `about.html`, `archive.html`,
`categories.html`, `rankings.html` and `match.html`, plus `robots.txt` and
`sitemap.xml`, now all point at `https://jrobles-27.github.io/TriviaRound/`.

Two things to know about that address. The path is **case-sensitive** —
`/TriviaRound/`, matching the repository name, not `/triviaround/`. And if you
ever rename the repository or buy a domain, these eight files have to be
updated together, or Google is told the canonical copy of each page lives
somewhere that no longer answers.

---

## 12. Point Supabase at the live site — done

Confirmed on the project:

```
site_url       https://jrobles-27.github.io/TriviaRound/
uri_allow_list http://localhost:8000/**,
               https://jrobles-27.github.io/TriviaRound/**
```

Both the live site and local development can complete a sign-in. The Google
Cloud redirect URI did not need to change — it points at Supabase, not at the
site.

**Still to confirm by hand:** sign in on the live site. Everything that does
not need an account has been checked there; the OAuth round trip from the
Pages origin has not, and it is the one thing a real visitor hits first.

---

## 13. Build tomorrow's round ahead of time — done

`pg_cron` 1.6.4 is enabled and job 1, `build-tomorrows-round`, is active on
`50 15 * * *` — 15:50 UTC, which is 23:50 Manila. It runs:

```sql
select public.build_daily_set((now() at time zone 'Asia/Manila')::date + 1);
```

The job is checked into `supabase/cron.sql`, so a rebuilt project gets it
back. Running that file twice is safe; it unschedules by name first.

Proved by running the command by hand: **2 December's round exists**, ten
questions, none of them from the original seed 25 — the first round drawn
from the full bank.

This was never load-bearing. `build_daily_set()` creates a day's questions on
first request regardless; the job only means the first player after midnight
is not the one who waits.

---

## 14. Generate the SEO pages — after a few days

A question becomes publicly visible only once it has appeared in a daily round
on an **earlier** date, so this produces nothing useful until the game has run
for a few days. That rule lives in the database, not the script, so the
generator cannot leak today's answers even by accident.

```powershell
python tools/build_pages.py --site-url https://jrobles-27.github.io/TriviaRound
```

Commit the generated `c/`, `r/` and `sitemap.xml`. Re-run it weekly; the
archive is what gives Google something to index.

---

## 15. Tell Google it exists

<https://search.google.com/search-console> → add your Pages URL as a property
→ submit `https://jrobles-27.github.io/TriviaRound/sitemap.xml`.

---

## Still open

Five decisions nobody has made yet. None blocks launch.

- Keep **Politics** enabled at launch, or hold it back?
- Should **free play count toward accuracy**, or only the daily round?
- Is **60 flat + up to 40 for speed** the right scoring split?
- Is a **midnight Manila reset** right for a global audience?
- The question bank's `verified` column says **yes on 45 rows and no on
  4,962**. Spot-checking found the content sound, but nothing has been
  systematically checked against sources. Decide whether that is a
  "fix-on-report" matter or something to work through before launch.
