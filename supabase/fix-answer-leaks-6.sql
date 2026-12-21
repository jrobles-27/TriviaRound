-- Trivia Round — answer leaks, batch 6: the looser bands, read one at a time.
-- One-off; not part of the run order. Run after leak-review.sql.
--
-- These flagged on a word that is sometimes a giveaway and sometimes just a
-- word the question cannot avoid, so each was read rather than ruled on. The
-- ones left alone are recorded in question_leak_ok at the end of this file,
-- with the reason, so the audit stops handing them back.
--
-- 429 is the question that started this: "Which Hayao Miyazaki film features
-- the forest spirit Totoro?"
--
-- Three pairs were also near-duplicates of each other. Rather than leave two
-- questions asking the same thing, each pair is split: 1057 now asks what the
-- WHO did in 2020, and 1262 asks for Cebu City by its nickname.

update public.questions set prompt =
  'Which Hayao Miyazaki film follows two sisters who meet a forest spirit and a cat-shaped bus?'
 where id = 429;

update public.questions set prompt =
  'Which Japanese animation house produced the 2001 film Spirited Away?'
 where id = 84;

update public.questions set prompt =
  'Which 1954 Akira Kurosawa film about villagers hiring swordsmen was remade as a Western?'
 where id = 221;

update public.questions set prompt =
  'Which UN agency, based in Geneva, leads the global response to disease outbreaks?'
 where id = 267;

update public.questions set prompt =
  'Which Philippine constitutional body runs and supervises the vote?'
 where id = 308;

update public.questions set prompt =
  'Which 1991 Philippine law devolved powers and resources to provinces, cities and barangays?'
 where id = 310;

update public.questions set prompt =
  'Which strait lies between the northern Philippines and Taiwan?'
 where id = 364;

update public.questions set prompt =
  'Which Manila park marks the site where the national hero was executed?'
 where id = 469;

update public.questions set prompt =
  'Which French revolutionary document of 1789 proclaimed that men are born free and equal?'
 where id = 480;

update public.questions set prompt =
  'Which Chinese classical novel sends the monk Xuanzang to India with the Monkey King?'
 where id = 487;

update public.questions set prompt =
  'Who presides over the upper chamber of the Philippine Congress?'
 where id = 631;

update public.questions set prompt =
  'Which Geneva-based body sets the rules of commerce between its member countries?'
 where id = 639;

update public.questions set prompt =
  'What is the Filipino term for a small neighbourhood shop selling goods in single portions?'
 where id = 640;

update public.questions set prompt =
  'Which Filipino dish is a deep-fried pork knuckle with crackling skin?'
 where id = 677;

update public.questions set prompt =
  'Which Chinese-origin word do Filipinos use for a noodle dish?'
 where id = 737;

update public.questions set prompt =
  'Which payment method draws money straight from a bank account at the point of sale?'
 where id = 789;

update public.questions set prompt =
  'What is the Philippines'' main securities market called?'
 where id = 796;

update public.questions set prompt =
  'In which film series does a boy wizard attend Hogwarts?'
 where id = 819;

update public.questions set prompt =
  'Which Philippine church has been the seat of the archbishop since the 1500s?'
 where id = 962;

-- Was a near-duplicate of 267; now asks something 267 does not.
update public.questions set prompt =
  'Which UN agency declared COVID-19 a pandemic in March 2020?'
 where id = 1057;

-- Was a near-duplicate of 449.
update public.questions set prompt =
  'Which Philippine city is known as the Queen City of the South?'
 where id = 1262;

update public.questions set prompt =
  'Which Philippine holiday on 30 November honours the Katipunan''s founder?'
 where id = 1282;

update public.questions set prompt =
  'Which Disney film follows a cub named Simba who must reclaim his father''s throne?'
 where id = 1476;

update public.questions set prompt =
  'Which Philippine natural wonder is a navigable river that flows beneath a mountain to the sea?'
 where id = 1534;

update public.questions set prompt =
  'What is the main gateway for overseas flights into the Philippines?'
 where id = 1545;

update public.questions set prompt =
  'Which Pampanga facility serves as an alternative gateway to Manila?'
 where id = 1546;

update public.questions set prompt =
  'Which Visayan roast pork is stuffed with lemongrass and needs no sauce?'
 where id = 1554;

update public.questions set prompt =
  'Which company created the Switch console?'
 where id = 1750;

update public.questions set prompt =
  'Which Lin-Manuel Miranda musical tells a US founding father''s story through hip-hop?'
 where id = 1820;

update public.questions set prompt =
  'Which Pixar film follows a waste-collecting robot left alone on Earth?'
 where id = 1855;

update public.questions set prompt =
  'Which Filipino romance starred John Lloyd Cruz and Bea Alonzo as Popoy and Basha?'
 where id = 1863;

update public.questions set prompt =
  'Which Filipino film starred Piolo Pascual and Toni Gonzaga as a chef and his former student?'
 where id = 1864;

update public.questions set prompt =
  'Which 2019 Filipino film starred Kathryn Bernardo and Daniel Padilla as workers in Hong Kong?'
 where id = 1865;

update public.questions set prompt =
  'Which Filipino broadcaster calls its stars and viewers Kapuso?'
 where id = 1866;

update public.questions set prompt =
  'Which Philippine conglomerate owns Globe Telecom and the Bank of the Philippine Islands?'
 where id = 1875;

update public.questions set prompt =
  'Which observatory launched in 2021 studies the universe in infrared from beyond the Moon?'
 where id = 2124;

update public.questions set prompt =
  'Which Jules Verne novel sends Phileas Fogg round the globe against a wager?'
 where id = 2200;

update public.questions set prompt =
  'Which Lucy Maud Montgomery novel follows a red-haired orphan sent to Prince Edward Island?'
 where id = 2217;

update public.questions set prompt =
  'Which Maurice Sendak picture book sends Max to an island of monsters?'
 where id = 2223;

update public.questions set prompt =
  'Which Tennyson poem commemorates a doomed cavalry attack at Balaclava?'
 where id = 2226;

update public.questions set prompt =
  'Which German dessert layers chocolate sponge with cherries and cream?'
 where id = 2290;

update public.questions set prompt =
  'Which Beijing speciality is served as crisp skin with pancakes, spring onion and hoisin?'
 where id = 2315;

update public.questions set prompt =
  'Which Sichuan dish is spicy bean curd with minced meat?'
 where id = 2316;

update public.questions set prompt =
  'Which stir-fried rice noodle dish is Thailand''s best-known street food?'
 where id = 2333;

update public.questions set prompt =
  'Which Singaporean dish is poached poultry with fragrant rice and chilli sauce?'
 where id = 2341;

update public.questions set prompt =
  'Which Singaporean dish is crab in a sweet and spicy tomato sauce?'
 where id = 2342;

update public.questions set prompt =
  'Which Caribbean dish is meat marinated in allspice and scotch bonnet, then smoked?'
 where id = 2352;

update public.questions set prompt =
  'Which British takeaway dish pairs battered cod or haddock with fried potato?'
 where id = 2361;

update public.questions set prompt =
  'Which material is coloured with metal oxides to make traditional church windows?'
 where id = 2443;

-- ------------------------------------------------------- read and left alone
--
-- The shared word here identifies nothing, because the question cannot be
-- asked without it. A capital named after its country is the clearest case:
-- there is no way to ask for Mexico City without saying Mexico, and the
-- question is still a fair thing to know.

insert into public.question_leak_ok (question_id, note, prompt_seen)
select q.id, v.note, q.prompt
from (values
  (3,   'The wall was the Berlin Wall; the question cannot avoid Berlin.'),
  (418, 'The route is defined by its two endpoints, which the prompt must name.'),
  (449, 'A province and its capital share a name; unavoidable.'),
  (898, 'Singapore is a city-state. Unavoidable, and still worth asking.'),
  (899, 'A capital named after its country. Unavoidable.'),
  (941, 'A region and its capital share a name; unavoidable.')
) as v(id, note)
join public.questions q on q.id = v.id
on conflict (question_id) do update
  set note = excluded.note, prompt_seen = excluded.prompt_seen, reviewed_at = now();

select (select count(*) from public.question_leak_ok) as accepted,
       (select count(*) from public.questions
         where status = 'live' and updated_at > created_at) as rewritten_total;
