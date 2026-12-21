-- Trivia Round — questions that gave their own answer away, batch 1 of the
-- audit in tools/answer_leaks.sql. One-off; not part of the run order.
--
-- Every one of these named its own answer in the prompt while no wrong option
-- carried the word, so the question could be answered without knowing
-- anything. All are fixed by rewriting the prompt rather than by changing the
-- options: the options are good distractors, and a prompt that has to avoid
-- saying the answer is usually a better question — "Which city has the
-- Sydney Opera House?" becomes one you can actually get wrong.
--
-- Only the prompt changes. Answers, options and categories are untouched, so
-- nothing already answered becomes wrong in hindsight.

update public.questions set prompt =
  'Which Indian conglomerate, founded in 1868, owns Jaguar Land Rover and Air India?'
 where id = 293;

update public.questions set prompt =
  'Which Batangas lake surrounds Volcano Island?'
 where id = 362;

update public.questions set prompt =
  'What name is given to the 1942 forced march of Filipino and American prisoners of war to Camp O''Donnell?'
 where id = 472;

update public.questions set prompt =
  'Which African river is the world''s deepest and empties into the Atlantic?'
 where id = 495;

update public.questions set prompt =
  'Which Spanish word did the Tagalog word for table come from?'
 where id = 736;

update public.questions set prompt =
  'Which punctuation ends an interrogative sentence?'
 where id = 913;

update public.questions set prompt =
  'Which Cebu church houses the oldest Christian relic in the Philippines?'
 where id = 963;

update public.questions set prompt =
  'Who collected the fairy tales Hansel and Gretel, Rapunzel and Snow White?'
 where id = 1073;

update public.questions set prompt =
  'Which 2018 Philippine law created the autonomous region that replaced the ARMM?'
 where id = 1243;

update public.questions set prompt =
  'Which fruit is known as guyabano in Filipino?'
 where id = 1266;

update public.questions set prompt =
  'Which ancient wonder was a tower on the island of Pharos that guided ships?'
 where id = 1303;

update public.questions set prompt =
  'Which Brazilian music style blends samba with cool jazz, as in The Girl from Ipanema?'
 where id = 1421;

update public.questions set prompt =
  'Which Filipino cold dessert is a salad of young coconut strips in green gelatin and cream?'
 where id = 1564;

update public.questions set prompt =
  'Which legendary fairy-like woman is said to guard a mountain in Laguna?'
 where id = 1574;

update public.questions set prompt =
  'What is the capital of the Gulf state bordered by Iraq and Saudi Arabia?'
 where id = 1728;

update public.questions set prompt =
  'Which city has the sail-shaped opera house on Bennelong Point?'
 where id = 1768;

update public.questions set prompt =
  'Which designer created the little black dress and the No. 5 perfume?'
 where id = 1778;

update public.questions set prompt =
  'Which tubular garment is worn by Muslim Filipinos in Mindanao?'
 where id = 1789;

update public.questions set prompt =
  'Which Spanish series features robbers in red jumpsuits and Salvador Dali masks?'
 where id = 1849;

update public.questions set prompt =
  'Which Philippine telecom company owns Smart Communications?'
 where id = 1876;

update public.questions set prompt =
  'Which Philippine agency collects duties and taxes on imported goods?'
 where id = 1890;

-- The options here are weak as well as leaky; flagged in the audit notes for
-- a second look. The prompt at least no longer says "coin".
update public.questions set prompt =
  'Which Philippine denomination has the same diameter as the 25-centavo piece?'
 where id = 1892;

update public.questions set prompt =
  'Which ancient wonder was a giant bronze statue of Helios at a Greek island harbour?'
 where id = 1988;

update public.questions set prompt =
  'Which Himalayan kingdom measures its progress by Gross National Happiness?'
 where id = 2192;

update public.questions set prompt =
  'Which Mary Shelley novel has a scientist who builds a creature from corpses?'
 where id = 2201;

update public.questions set prompt =
  'Which E. B. White novel has a spider who saves a pig named Wilbur?'
 where id = 2221;

update public.questions set prompt =
  'Which Shakespeare play has a Danish prince who sees his father''s ghost?'
 where id = 2233;

update public.questions set prompt =
  'Which Shakespeare play has a Venetian general deceived by his ensign Iago?'
 where id = 2234;

update public.questions set prompt =
  'Which Shakespeare play opens with three witches on a Scottish heath?'
 where id = 2235;

update public.questions set prompt =
  'Which country hosts the Formula One race run on the streets of Monte Carlo?'
 where id = 2268;

update public.questions set prompt =
  'Which Swiss chocolate brand makes a triangular bar showing the Matterhorn?'
 where id = 2293;

update public.questions set prompt =
  'Which spiced orange-gourd pie is served at American Thanksgiving?'
 where id = 2354;

update public.questions set prompt =
  'Which Southern American dish pairs fried poultry with a breakfast batter cake and syrup?'
 where id = 2355;

update public.questions set prompt =
  'Which spice is the seed of a Banda Islands evergreen whose aril is sold as mace?'
 where id = 2400;

update public.questions set prompt =
  'Which herb is called cilantro in the United States?'
 where id = 2401;

update public.questions set prompt =
  'Which sweetener is made from the sap of the Mexican succulent also used for tequila?'
 where id = 2411;

update public.questions set prompt =
  'Which zero-calorie sweetener comes from the leaves of a South American shrub?'
 where id = 2412;

update public.questions set prompt =
  'Which plant''s cured bean pods flavour ice cream and custard?'
 where id = 2415;

update public.questions set prompt =
  'Which typeface was designed for the London Underground in 1916?'
 where id = 2435;

update public.questions set prompt =
  'Which Amsterdam museum holds the largest collection of works by the painter of Sunflowers?'
 where id = 2479;

select count(*) as rewritten
from public.questions
where id in (293, 362, 472, 495, 736, 913, 963, 1073, 1243, 1266, 1303, 1421,
             1564, 1574, 1728, 1768, 1778, 1789, 1849, 1876, 1890, 1892, 1988,
             2192, 2201, 2221, 2233, 2234, 2235, 2268, 2293, 2354, 2355, 2400,
             2401, 2411, 2412, 2415, 2435, 2479)
  and updated_at > created_at;
