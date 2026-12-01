# Trivia Round — question bank brief

## What you are writing

Trivia Round is a daily trivia website. Every player gets the same ten
questions each day, there is a free-play mode across fifteen categories, and
there are timed multiplayer rooms. Questions are multiple choice, **at most
four options**, with a 30-second clock each. A correct answer scores 60 points
plus up to 40 more for speed.

The audience is global but skews heavily Filipino, so a meaningful share of the
bank should be of genuine interest to players in the Philippines — not tourism
clichés, but the history, geography, language, food, sport and culture a
Filipino would recognise and a curious outsider could still learn from.

Two consequences worth keeping in mind while you write:

- **The player never sees the answer until they lock one in.** The question has
  to stand on its own, with no "see below" or "pick the best answer".
- **The explanation is read immediately after answering**, by someone who just
  got it right or wrong. It should teach, in one or two sentences.

## Deliverable

One UTF-8 CSV file, `questions.csv`, with **at least 1,000 rows** plus a header
row. If you would rather work in batches, deliver `questions-001.csv`,
`questions-002.csv` … with the identical header in each, 200–250 rows apiece.

## Columns

The header row must be exactly this, lowercase, in this order:

```
question,option_a,option_b,option_c,option_d,answer,explanation,category,country,difficulty
```

| Column | Required | What goes in it |
| --- | --- | --- |
| `question` | yes | The prompt. One sentence, ends in a question mark, 50–110 characters. |
| `option_a` | yes | First choice. |
| `option_b` | yes | Second choice. |
| `option_c` | no | Third choice. Leave blank only for true/false and yes/no items. |
| `option_d` | no | Fourth choice. Same rule. |
| `answer` | yes | **The full text of the correct option, copied character for character** from whichever of `option_a`–`option_d` is right. Not a letter, not an index. |
| `explanation` | yes | Why that answer is right, plus at most one further fact on the same subject. 1–2 sentences, 200 characters maximum. |
| `category` | yes | Exactly one slug from the list below. |
| `country` | no | The country the question is *about*. Blank when the question is global or belongs to no one country. |
| `difficulty` | yes | `easy`, `medium` or `hard`. |

`answer` must match one of the options exactly — same spelling, same casing,
same punctuation, no trailing space. That is how the row is graded on import,
and a mismatch rejects the row.

### Categories

Use the slug, not the display name:

| slug | covers |
| --- | --- |
| `history` | events, periods, figures, wars, empires, revolutions |
| `science` | physics, chemistry, biology, astronomy, earth science |
| `mathematics` | number, geometry, logic, famous problems and mathematicians |
| `geography` | countries, capitals, rivers, mountains, climate, maps |
| `technology` | computing, the internet, engineering, inventions |
| `literature` | novels, poetry, authors, myths and folklore |
| `film-tv` | cinema, television, animation, streaming |
| `music` | artists, genres, instruments, theory, music history |
| `sport` | rules, records, tournaments, athletes |
| `health-body` | anatomy, nutrition, medicine, fitness, public health |
| `food` | dishes, ingredients, cooking, drinks, food history |
| `art-design` | painting, sculpture, architecture, photography, design |
| `language` | etymology, grammar, writing systems, loanwords, idioms |
| `business` | companies, economics, trade, money, brands |
| `politics` | systems of government, constitutions, institutions, treaties |

A question goes in exactly one category. If it genuinely fits two, pick the one
a player would guess first.

### Country

Write the **common English short name**: `Philippines`, `United States`,
`United Kingdom`, `South Korea`, `Japan`, `Mexico`. Not `USA`, not
`Republic of the Philippines`, not an ISO code.

- Fill it when the question's subject belongs to one country — a Filipino
  dish, a Japanese director, the Brazilian league, the French revolution.
- **Leave it blank** when the subject is global, scientific, mathematical or
  spans many countries: the speed of light, the parts of a cell, who invented
  the printing press, which ocean is largest.
- For a question about two countries, name the one the answer is about, or
  leave it blank if neither dominates.
- `country` is independent of `category`. A question can be `food` +
  `Philippines`, or `history` + `Philippines`, or `science` + blank.

## Coverage targets

These are targets for the full 1,000+, not for each batch. Miss one by a few
percent and nobody minds; miss one by half and the game feels lopsided.

**By category** — every category between **5% and 10%** of the file. At 1,000
questions that is 50 at the floor and 100 at the ceiling; at 1,500 it is 75 and
150. Work in shares, not counts, so the targets still hold if you write more.

The ceiling is not bureaucracy. The daily ten are drawn at random from the
whole live pool with no balancing, so **a category's share of the bank is its
expected share of what every player sees each morning.** Write 300 History
questions out of 1,000 and three of every ten daily questions are History,
every day, for everyone. The floor matters for the opposite reason: free play
lets a player pick one category and keep going, and a category with 20
questions in it runs dry in two sittings.

Mathematics and Language are the two people under-write. Give them their full
share.

**By country**

| | share | roughly |
| --- | --- | --- |
| Blank (global) | 45% | 450 |
| `Philippines` | 25% | 250 |
| Everything else | 30% | 300 |

Within that last 30%, no single country should exceed 8% of the whole file
(80 questions). Spread it: the Americas, Europe, Africa, the Middle East,
South Asia, East and Southeast Asia, Oceania. Resist the pull toward the
United States and the United Kingdom.

The 250 Philippine questions should be spread across all fifteen categories
too, not piled into History and Geography. Filipino food, Filipino cinema,
Tagalog and Cebuano etymology, Philippine basketball and boxing, local science
and industry, the 1987 Constitution — all fair game.

**By difficulty** — about 35% `easy`, 45% `medium`, 20% `hard`.

- `easy`: most adults who follow the subject at all would get it.
- `medium`: needs real familiarity, or a good guess from the options.
- `hard`: an enthusiast's question. Still fair — hard means obscure, not
  tricky.

**By format** — at most 15% true/false or yes/no. The rest are four options.

## Writing rules

**Check every answer against at least two independent sources. Do not write
from recall.** This is the rule that outranks the rest. A wrong answer in a
trivia game is not a typo — the player is told they were wrong when they were
right, the explanation then argues for the error, and the only way it ever
gets found is a player bothering to file a report.

- **Two sources that do not derive from each other.** Three sites all
  paraphrasing the same Wikipedia paragraph are one source. Aim for a primary
  or authoritative one: the institution itself, an official statistics office,
  a published reference work, a standards document, a peer-reviewed paper. For
  Philippine subjects, the government agency concerned, the National
  Historical Commission, the Philippine Statistics Authority, or an
  established Philippine broadsheet.
- **Trivia sites are not sources.** Quiz aggregators copy each other, errors
  included, which is exactly how the same wrong answer ends up on forty pages
  and reads as consensus. If nothing but quiz sites carries the fact, cut the
  question.
- **Verify the distractors too, not just the answer.** A distractor that turns
  out to be true as well breaks the question even though the key is right.
  This is the most common way a question goes wrong.
- **Numbers, dates and names get checked character by character** — a
  transposed year or a misspelled surname fails the player just as hard as a
  wrong key.
- **If two reputable sources disagree, don't arbitrate. Drop the question.**
  There are a thousand others to write, and a contested fact is a report
  waiting to happen.
- The same goes for anything you found yourself half-remembering while
  writing. If you had to reconstruct it, verify it or cut it.

**One defensible answer.** If a knowledgeable player could argue for a second
option, rewrite it. Avoid "best", "most famous", "greatest" — those are
opinions wearing a fact's clothes.

**Distractors must be plausible and parallel.** Same type of thing as the
answer, similar length, similar register. If the answer is a city, all four are
cities. No joke options, no obvious throwaways — a player who knows nothing
should have a real one-in-four chance, and a player who half-knows should have
to think.

**The answer must be the same whenever the question is asked.** This is the
rule most worth getting right, because a question that rots is wrong on the
screen of every player who sees it after it turns, and nobody notices until
one of them reports it.

Reach for the fixed version of the question instead of the floating one:

| Don't | Do |
| --- | --- |
| Who is the current president of the United States? | Who was the 16th president of the United States? |
| What is the world's tallest building? | Which building became the world's tallest when it opened in 2010? |
| Who holds the record for most Grand Slam titles? | Who won the first Grand Slam of the Open Era, in 1968? |
| How many countries are in the European Union? | How many countries signed the Treaty of Rome in 1957? |
| What is the population of Manila? | Which Philippine city was the capital before Manila? |

So: no current office-holders, no reigning champions, no "world's largest /
tallest / richest", no company valuations, no populations, no "latest" or
"most recent" anything. Ordinals, founding dates, firsts, and completed events
are all safe. If a fact genuinely needs a moment in time, name that moment
inside the question — "Which country hosted the 2016 Summer Olympics?" is
fine forever.

**Don't leak the answer.** Watch for the giveaways: the correct option being
noticeably longer or more specific, grammar that only agrees with one option
("an …"), or a word repeated from the question stem.

**Negations sparingly.** "Which of these is NOT …" is allowed for at most 3% of
the file, and `NOT` must be capitalised when you use it.

**Explanations are short and on the subject.** One or two sentences, 200
characters at the outside. State why the answer is right, then at most one
further fact about *that same subject* — not a tangent, not a second mini-
lesson. Never open with "The answer is" or "Correct!"; the screen already
shows which option was right.

> Good: "Mayon sits in Albay, in the Bicol Region. Its near-perfect cone comes
> from being a stratovolcano built up by layer after layer of eruption."
>
> Bad: "The answer is Albay because Mayon is in Albay."

**Spelling of proper nouns is part of the job**, especially Filipino ones:
Baguio, Cebu, Iloilo, Zamboanga, Rizal, Bonifacio, Katipunan, adobo, sinigang,
Lapu-Lapu. A misspelled name in a trivia game reads as carelessness.

**No duplicates and no near-duplicates.** Two questions on the same fact from
different angles is one question too many. Keep a mental list of subjects
already used; a thousand questions means a thousand distinct subjects.

**Keep it clean and neutral.** Politics questions are civics and history —
institutions, constitutions, how systems work — never partisan framing, never
"which party was right". Nothing about living private individuals, no religious
doctrine presented as fact, no gore, no stereotypes about a nationality or
ethnic group.

**Plain text only.** No markdown, no HTML, no emoji, no footnote markers. Plain
ASCII quotes and hyphens are fine and are safest.

**Length discipline.** The clock is 30 seconds and most players are on a
phone, so reading time is playing time. A prompt that takes eight seconds to
parse has taken a quarter of the round.

| | aim for | never past |
| --- | --- | --- |
| `question` | 50–110 characters, one sentence | 130 |
| each option | under 40 characters | 60 |
| `explanation` | 1–2 sentences, 100–180 characters | 200 |

One sentence means one: no scene-setting clause before the question, no
parenthetical aside, no "Consider the following." If a question needs a
preamble to make sense, it is the wrong question for this game.

## True/false and yes/no rows

```
question,option_a,option_b,option_c,option_d,answer,...
"Is Palawan the largest island in the Philippines?",True,False,,,False,...
```

`option_a` is `True`, `option_b` is `False`, `option_c` and `option_d` are
empty, and `answer` is either `True` or `False`. For a yes/no question use
`Yes` and `No` the same way. Don't mix the two in one row.

## Worked examples

```csv
question,option_a,option_b,option_c,option_d,answer,explanation,category,country,difficulty
"Which Philippine province is Mount Mayon in?",Albay,Sorsogon,Camarines Sur,Masbate,Albay,"Mayon sits in Albay, in the Bicol Region. Its near-perfect cone is built from layer on layer of eruption, which is what makes a stratovolcano.",geography,Philippines,easy
"What is the most abundant gas in Earth's atmosphere?",Oxygen,Nitrogen,Argon,Carbon dioxide,Nitrogen,"Nitrogen is about 78% of dry air, against roughly 21% oxygen. It is so unreactive that most life cannot use it directly from the air.",science,,easy
"Which Filipino dish simmers meat in vinegar, soy sauce, garlic and bay leaf?",Adobo,Sinigang,Kaldereta,Mechado,Adobo,"The vinegar does double duty as flavour and preservative, which is why adobo travelled well long before refrigeration.",food,Philippines,easy
"In Rizal's Noli Me Tangere, what is the name of Crisostomo Ibarra's childhood sweetheart?","Maria Clara","Sisa","Juli","Salome","Maria Clara","Maria Clara de los Santos became such a fixture of Philippine culture that the traditional dress is named after her.",literature,Philippines,medium
"Is zero an even number?",True,False,,,True,"Zero divides by two with no remainder, which is the whole definition of even. It sits between two odd numbers, as every even number does.",mathematics,,medium
"Which country won the first FIFA World Cup, in 1930?",Uruguay,Brazil,Argentina,Italy,Uruguay,"Uruguay hosted and won it, beating Argentina 4-2 in Montevideo. Only thirteen teams entered, four of them European.",sport,Uruguay,medium
```

## CSV mechanics

- **UTF-8**, no byte order mark if you can help it.
- **RFC 4180 quoting.** Any field containing a comma, a double quote or a line
  break must be wrapped in double quotes, and any double quote inside it
  doubled: `"She said ""no"" twice"`. When in doubt, quote the field.
- One row per line. No blank lines in the middle of the file. LF or CRLF both
  read fine.
- Don't reorder or rename the columns, and don't add extra ones.
- Don't leave a trailing space inside a field — it will break the `answer`
  match.

## Check your own file before handing it over

Run this. It catches the mistakes that cost the most time downstream.

```python
import csv, collections, re

CATS = {"history","science","mathematics","geography","technology","literature",
        "film-tv","music","sport","health-body","food","art-design","language",
        "business","politics"}

# Words that usually mean the answer will change. Not all are fatal — read each hit.
ROT = re.compile(r"\b(current(ly)?|today|nowadays|so far|to date|present day|"
                 r"most recent|latest|reigning|defending|world'?s (tallest|largest|"
                 r"biggest|richest|longest|fastest|smallest)|how many countries are)\b", re.I)

rows = list(csv.DictReader(open("questions.csv", encoding="utf-8-sig")))
seen, problems, review = {}, [], []

for n, r in enumerate(rows, start=2):
    opts = [r[k].strip() for k in ("option_a","option_b","option_c","option_d") if r[k].strip()]
    q, exp = r["question"].strip(), r["explanation"].strip()

    if len(opts) < 2:                     problems.append(f"{n}: fewer than 2 options")
    if len(opts) != len(set(opts)):       problems.append(f"{n}: duplicate options")
    if r["answer"].strip() not in opts:   problems.append(f"{n}: answer not among the options")
    if r["category"].strip() not in CATS: problems.append(f"{n}: bad category {r['category']!r}")
    if r["difficulty"].strip() not in {"easy","medium","hard"}:
                                          problems.append(f"{n}: bad difficulty")
    if not q.endswith("?"):               problems.append(f"{n}: question has no question mark")
    if not exp:                           problems.append(f"{n}: no explanation")
    if len(q) > 130:                      problems.append(f"{n}: question is {len(q)} chars")
    if len(exp) > 200:                    problems.append(f"{n}: explanation is {len(exp)} chars")
    for o in opts:
        if len(o) > 60:                   problems.append(f"{n}: option is {len(o)} chars")

    # Not errors — judgement calls. Abbreviations trip the sentence check, and
    # "the current in a circuit" trips the rot check. Read them, don't batch-fix.
    if ROT.search(q):                     review.append(f"{n}: rot? {q}")
    if re.search(r"[a-z]{2}\. [A-Z]", q): review.append(f"{n}: two sentences? {q}")

    key = re.sub(r"[^a-z0-9 ]", "", q.lower())
    if key in seen:                       problems.append(f"{n}: duplicate of row {seen[key]}")
    seen[key] = n

total = len(rows)
print(f"{total} rows, {len(problems)} problems")
for p in problems[:50]:
    print("  ", p)

print(f"\n{len(review)} rows to read by hand (answer may change, or two sentences):")
for h in review[:30]:
    print("  ", h)

print("\nby category (target 5-10% each):")
for cat, c in collections.Counter(r["category"] for r in rows).most_common():
    flag = "  <-- outside band" if not (0.05 <= c / total <= 0.10) else ""
    print(f"   {cat:<13} {c:>4}  {c / total:.1%}{flag}")

print("\nby difficulty (target 35/45/20):",
      {k: f"{v / total:.0%}" for k, v in collections.Counter(r["difficulty"] for r in rows).items()})

countries = collections.Counter(r["country"].strip() or "(blank)" for r in rows)
print(f"\nblank/global {countries['(blank)'] / total:.0%} (target 45%), "
      f"Philippines {countries['Philippines'] / total:.0%} (target 25%)")
print("top countries:", countries.most_common(12))
```

It must print **0 problems**, every category inside the band, and the
difficulty and country shares near their targets. The review list is a prompt
to read, not an error — some hits are innocent, like "the current in a
circuit" — but each one needs a decision before you hand the file over.

## And finally

A thousand questions written carelessly is worse than four hundred written
well, because every weak question is one a real player will hit on a real
morning and remember. The row count is the easiest target here to hit and the
least worth hitting: if verifying properly means you deliver 700 instead of
1,000, deliver 700 and say so. Padding the file with unchecked rows is the one
outcome there is no way to fix later, because nobody knows which rows they
are.
