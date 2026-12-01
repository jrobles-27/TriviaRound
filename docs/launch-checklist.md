# Trivia Round — launch checklist

Do these in order. Steps 1–9 get the game running on your machine with the
real question bank behind it; 10–15 put it on the internet. Nothing after
step 1 is hard to undo.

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

## 3. Run the SQL, in this order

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

## 4. Turn on Google sign-in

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

## 5. Put the keys in the site

Supabase → Settings → **Data API** for the URL, Settings → **API Keys** for
the anon (publishable) key. Then edit `assets/js/config.js`:

```js
export const SUPABASE_URL = 'https://abcdefgh.supabase.co';
export const SUPABASE_ANON_KEY = 'eyJhbGci...';
```

The anon key belongs in public source — it identifies the project and grants
nothing, because every table is behind row-level security. **The
`service_role` key never goes in a file.**

---

## 6. Run the site locally

```powershell
python -m http.server 8000
```

Open <http://localhost:8000>. The "Sample data" banner should be gone. Sign in
with Google once — that creates your profile row, which the next step needs.

---

## 7. Make yourself an admin

SQL Editor, after you have signed in at least once:

```sql
update public.profiles set role = 'admin' where username = 'your-handle';
```

Not sure of your handle? `select id, username, display_name from public.profiles;`

---

## 8. Load the question bank

This is the one step that uses the `service_role` key — Supabase → Settings →
API Keys → `service_role`, revealed. It bypasses every security rule, so paste
it into the terminal only, never into a file.

```powershell
$env:SUPABASE_URL = "https://abcdefgh.supabase.co"
```

```powershell
$env:SUPABASE_SERVICE_KEY = "<service_role key>"
```

Check first — this writes nothing:

```powershell
python tools/import_questions.py data/data-bank-set1.csv --dry-run
```

It should report about **4,828 rows ready** out of 5,007, with 179 skipped as
near-identical to an earlier question. Then load them:

```powershell
python tools/import_questions.py data/data-bank-set1.csv
```

Running it twice is harmless — it skips prompts already in the table.

---

## 9. Check it worked

In the SQL editor:

```sql
select status, count(*) from public.questions group by status;
```

```sql
select c.name, count(*) from public.questions q
  join public.categories c on c.id = q.category_id
 group by c.name order by 2 desc;
```

```sql
select coalesce(country, '(global)') as country, count(*)
  from public.questions group by 1 order by 2 desc limit 12;
```

Then play a round at <http://localhost:8000/play.html?mode=daily>. You should
see a category chip, a country chip where the question has one, a real
explanation after locking in, and a score. Check `admin.html` loads its stats
too.

---

## 10. Push, and turn on Pages

The repository and the remote already exist, so this is Push origin in GitHub
Desktop, or:

```powershell
& "$env:LOCALAPPDATA\GitHubDesktop\app-3.7.1\resources\app\git\cmd\git.exe" push -u origin main
```

**Turn on Pages:** repository → Settings → Pages → Source: *Deploy from a
branch* → Branch `main`, folder `/ (root)` → Save. The site appears at
**<https://jrobles-27.github.io/TriviaRound/>** in a minute or two.

If the repository is private, Pages needs a paid plan — make it public, or
expect the URL to 404.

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

## 12. Point Supabase at the live site

Authentication → URL Configuration:

- **Site URL**: `https://jrobles-27.github.io/TriviaRound/`
- **Redirect URLs**: keep `http://localhost:8000/**` and add
  `https://jrobles-27.github.io/TriviaRound/**`

The Google Cloud redirect URI does not change — it points at Supabase, not at
your site.

Then sign in on the live site to confirm the round trip works.

---

## 13. Build tomorrow's round ahead of time

`build_daily_set()` creates a day's questions on the first request, so nothing
breaks without this. It just means one unlucky player waits an extra moment at
midnight.

Supabase → Integrations → Cron → new job, daily at **15:50 UTC** (23:50
Manila):

```sql
select public.build_daily_set((now() at time zone 'Asia/Manila')::date + 1);
```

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
